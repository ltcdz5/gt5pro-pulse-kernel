// SPDX-License-Identifier: GPL-2.0-only
/*
 * Pulse active reclaim controller for MemGuard.
 *
 * The controller is deliberately userspace-only.  It uses cgroup v2
 * memory.reclaim, keeps a small global budget and never runs a reclaim
 * request against a group that still contains a foreground process.
 */
#define _GNU_SOURCE
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <glob.h>
#include <limits.h>
#include <signal.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

#define VERSION "0.1.2"
#define DEFAULT_STATE "/data/adb/pulse-kernel-addon"
#define DEFAULT_CGROUP "/sys/fs/cgroup/apps"
#ifndef PROACTIVE_OWNER_PATH
#define PROACTIVE_OWNER_PATH "/sys/kernel/mm/memcomp/proactive_owner"
#endif
#define MAX_APPS 64
#define MAX_COOLDOWNS 64
#define MAX_PATH 1024
#define MAX_LINE 256

struct config {
	int enabled;
	unsigned long step_kb;
	unsigned long window_kb;
	unsigned int window_sec;
	unsigned int low_pct;
	unsigned int high_pct;
	double psi_start;
	double psi_stop;
	double cpu_busy;
	unsigned int idle_ms;
	unsigned int active_ms;
	unsigned int app_cooldown_sec;
	unsigned int max_actions;
	unsigned long min_anon_mb;
	int secondary_enabled;
	unsigned long secondary_step_kb;
	unsigned int secondary_cooldown_sec;
};

struct sample {
	double mem_avail_pct;
	double psi_some;
	double psi_some60;
	double psi_full;
	double cpu_some;
	int screen_on;
};

struct app {
	int uid;
	unsigned long anon;
	unsigned long inactive_anon;
	unsigned long current;
	unsigned long refault;
	unsigned long activate;
	int min_adj;
	char path[MAX_PATH];
};

struct cooldown {
	int uid;
	uint64_t until_ms;
};

struct policy {
	uint64_t window_start_ms;
	unsigned long window_spent_kb;
	unsigned int window_actions;
	int active;
	int fail_streak;
	uint64_t backoff_until_ms;
	struct cooldown cooldowns[MAX_COOLDOWNS];
};

struct stats {
	unsigned long scans;
	unsigned long actions;
	unsigned long effective;
	unsigned long ineffective;
	unsigned long write_fail;
	unsigned long requested_kb;
	unsigned long released_kb;
	int last_uid;
	unsigned long last_requested_kb;
	unsigned long last_released_kb;
	double last_psi_some;
	double last_mem_avail_pct;
	uint64_t started_ms;
};

struct decision {
	int act;
	int uid;
	int tier;
	unsigned long request_kb;
	const char *reason;
};

static volatile sig_atomic_t stop_requested;
static const char *state_dir = DEFAULT_STATE;
static const char *cgroup_root = DEFAULT_CGROUP;
static struct stats stats;
static FILE *log_file;
static int daemon_running;
static bool addon_claimed;

static uint64_t now_ms(void)
{
	struct timespec ts;

	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static int read_line(const char *path, char *buf, size_t len)
{
	FILE *f = fopen(path, "r");

	if (!f)
		return -1;
	if (!fgets(buf, len, f)) {
		fclose(f);
		return -1;
	}
	fclose(f);
	buf[strcspn(buf, "\r\n")] = '\0';
	return 0;
}

static int join_path(char *dst, size_t dst_len, const char *base,
		     const char *suffix)
{
	size_t base_len = strlen(base);
	size_t suffix_len = strlen(suffix);

	if (base_len + suffix_len + 1 > dst_len)
		return -1;
	memcpy(dst, base, base_len);
	memcpy(dst + base_len, suffix, suffix_len + 1);
	return 0;
}

static int lock_daemon(void)
{
	char path[MAX_PATH];
	int fd;

	if (join_path(path, sizeof(path), state_dir, "/pulse-reclaim.lock")) {
		errno = ENAMETOOLONG;
		return -1;
	}
	fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0600);
	if (fd < 0)
		return -1;
	if (flock(fd, LOCK_EX | LOCK_NB)) {
		int saved_errno = errno;

		close(fd);
		errno = saved_errno;
		return -1;
	}
	return fd;
}

static int write_owner(const char *role)
{
	int fd = open(PROACTIVE_OWNER_PATH, O_WRONLY | O_CLOEXEC | O_NOFOLLOW | O_TRUNC);
	size_t length = strlen(role);
	ssize_t written;
	int saved_errno;

	if (fd < 0)
		return -1;
	do {
		written = write(fd, role, length);
	} while (written < 0 && errno == EINTR);
	saved_errno = written < 0 ? errno : EIO;
	close(fd);
	if (written != (ssize_t)length) {
		errno = saved_errno;
		return -1;
	}
	return 0;
}

static bool owns_addon_role(void)
{
	char role[32];

	return !addon_claimed ||
	       (!read_line(PROACTIVE_OWNER_PATH, role, sizeof(role)) && !strcmp(role, "addon"));
}

static int claim_addon_role(void)
{
	struct stat entry;
	char role[32];

	if (lstat(PROACTIVE_OWNER_PATH, &entry))
		return errno == ENOENT ? 0 : -1;
	if (!S_ISREG(entry.st_mode) || read_line(PROACTIVE_OWNER_PATH, role, sizeof(role))) {
		errno = EIO;
		return -1;
	}
	if (strcmp(role, "none") && strcmp(role, "addon")) {
		errno = !strcmp(role, "kernel") ? EBUSY : EPROTO;
		return -1;
	}
	if (write_owner("addon\n"))
		return -1;
	addon_claimed = true;
	if (!owns_addon_role()) {
		errno = EIO;
		return -1;
	}
	return 0;
}

static unsigned long read_ulong(const char *path, unsigned long fallback)
{
	char buf[64];
	char *end;
	unsigned long value;

	if (read_line(path, buf, sizeof(buf)))
		return fallback;
	errno = 0;
	value = strtoul(buf, &end, 10);
	if (errno || end == buf)
		return fallback;
	return value;
}

static int read_meminfo(unsigned long *total_kb, unsigned long *avail_kb)
{
	FILE *f = fopen("/proc/meminfo", "r");
	char line[MAX_LINE];
	int got_total = 0, got_avail = 0;

	if (!f)
		return -1;
	while (fgets(line, sizeof(line), f)) {
		if (sscanf(line, "MemTotal: %lu kB", total_kb) == 1)
			got_total = 1;
		else if (sscanf(line, "MemAvailable: %lu kB", avail_kb) == 1)
			got_avail = 1;
	}
	fclose(f);
	return got_total && got_avail ? 0 : -1;
}

static int read_pressure(const char *path, double *some, double *some60,
			 double *full)
{
	FILE *f = fopen(path, "r");
	char line[MAX_LINE];
	int got_some = 0, got_full = 0;
	double s60 = 0;

	if (!f)
		return -1;
	while (fgets(line, sizeof(line), f)) {
		int n = sscanf(line, "some avg10=%lf avg60=%lf", some, &s60);

		if (n >= 1) {
			got_some = 1;
			if (n < 2)
				s60 = *some;
		} else if (sscanf(line, "full avg10=%lf", full) == 1) {
			got_full = 1;
		}
	}
	fclose(f);
	if (!got_full)
		*full = 0;
	if (some60)
		*some60 = got_some ? s60 : 0;
	return got_some ? 0 : -1;
}

static int read_screen_on(void)
{
	unsigned long actual, brightness;

	actual = read_ulong("/sys/class/backlight/panel0-backlight/actual_brightness",
			    ULONG_MAX);
	brightness = read_ulong("/sys/class/backlight/panel0-backlight/brightness",
				ULONG_MAX);
	if (actual == ULONG_MAX && brightness == ULONG_MAX)
		return 1; /* conservative: treat unknown as visible */
	if (actual == ULONG_MAX)
		actual = 0;
	if (brightness == ULONG_MAX)
		brightness = 0;
	return actual > 0 || brightness > 0;
}

static int read_sample(struct sample *sample)
{
	unsigned long total, avail;
	double cpu_full;

	if (read_meminfo(&total, &avail) || !total)
		return -1;
	sample->mem_avail_pct = (double)avail * 100.0 / (double)total;
	if (read_pressure("/proc/pressure/memory", &sample->psi_some,
			  &sample->psi_some60, &sample->psi_full))
		return -1;
	if (read_pressure("/proc/pressure/cpu", &sample->cpu_some, NULL,
			  &cpu_full))
		return -1;
	sample->screen_on = read_screen_on();
	return 0;
}

static void default_config(struct config *cfg)
{
	memset(cfg, 0, sizeof(*cfg));
	cfg->enabled = 0;
	cfg->step_kb = 8192;
	cfg->window_kb = 131072;
	cfg->window_sec = 60;
	cfg->low_pct = 8;
	cfg->high_pct = 28;
	cfg->psi_start = 0.45;
	cfg->psi_stop = 0.12;
	cfg->cpu_busy = 25.0;
	cfg->idle_ms = 5000;
	cfg->active_ms = 1000;
	cfg->app_cooldown_sec = 90;
	cfg->max_actions = 8;
	cfg->min_anon_mb = 32;
	cfg->secondary_enabled = 1;
	cfg->secondary_step_kb = 4096;
	cfg->secondary_cooldown_sec = 600;
}

static void parse_config(const char *path, struct config *cfg)
{
	FILE *f;
	char line[MAX_LINE];

	default_config(cfg);
	f = fopen(path, "r");
	if (!f)
		return;
	while (fgets(line, sizeof(line), f)) {
		char *eq = strchr(line, '=');
		char *key = line;
		char *value;

		if (!eq)
			continue;
		*eq = '\0';
		value = eq + 1;
		value[strcspn(value, "\r\n")] = '\0';
		while (isspace((unsigned char)*key))
			key++;
		while (isspace((unsigned char)*value))
			value++;
		if (!strcmp(key, "enabled"))
			cfg->enabled = atoi(value) != 0;
		else if (!strcmp(key, "step_kb"))
			cfg->step_kb = strtoul(value, NULL, 10);
		else if (!strcmp(key, "window_kb"))
			cfg->window_kb = strtoul(value, NULL, 10);
		else if (!strcmp(key, "window_sec"))
			cfg->window_sec = strtoul(value, NULL, 10);
		else if (!strcmp(key, "low_pct"))
			cfg->low_pct = strtoul(value, NULL, 10);
		else if (!strcmp(key, "high_pct"))
			cfg->high_pct = strtoul(value, NULL, 10);
		else if (!strcmp(key, "psi_start"))
			cfg->psi_start = strtod(value, NULL);
		else if (!strcmp(key, "psi_stop"))
			cfg->psi_stop = strtod(value, NULL);
		else if (!strcmp(key, "cpu_busy"))
			cfg->cpu_busy = strtod(value, NULL);
		else if (!strcmp(key, "idle_ms"))
			cfg->idle_ms = strtoul(value, NULL, 10);
		else if (!strcmp(key, "active_ms"))
			cfg->active_ms = strtoul(value, NULL, 10);
		else if (!strcmp(key, "app_cooldown_sec"))
			cfg->app_cooldown_sec = strtoul(value, NULL, 10);
		else if (!strcmp(key, "max_actions"))
			cfg->max_actions = strtoul(value, NULL, 10);
		else if (!strcmp(key, "min_anon_mb"))
			cfg->min_anon_mb = strtoul(value, NULL, 10);
		else if (!strcmp(key, "secondary_enabled"))
			cfg->secondary_enabled = atoi(value) != 0;
		else if (!strcmp(key, "secondary_step_kb"))
			cfg->secondary_step_kb = strtoul(value, NULL, 10);
		else if (!strcmp(key, "secondary_cooldown_sec"))
			cfg->secondary_cooldown_sec = strtoul(value, NULL, 10);
	}
	fclose(f);
}

static int font_contains(const char *text, const char *needle)
{
	return strstr(text, needle) != NULL;
}

static int is_protected_cmdline(const char *cmd)
{
	static const char *const names[] = {
		"system_server", "surfaceflinger", "com.android.systemui",
		"com.android.launcher", "com.oplus.camera", "com.android.camera",
		"com.oplus.keyboard", "com.baidu.input", "com.sohu.input",
		"com.heytap.colorfulengine", "com.oplus.blur",
		"com.tencent.tmgp", "com.miHoYo", "com.netease",
		"com.epicgames", "com.activision", "com.garena",
		"com.riotgames", "com.tencent.lolm", "com.levelinfinite",
		"com.supercell",
	};
	size_t i;

	for (i = 0; i < sizeof(names) / sizeof(names[0]); i++)
		if (font_contains(cmd, names[i]))
			return 1;
	return 0;
}

static int scan_pid_group(const char *uid_path, int *min_adj, char *cmd,
			  size_t cmd_len)
{
	DIR *dir;
	struct dirent *de;
	int pids = 0;
	int unknown = 1;

	*min_adj = 10000;
	cmd[0] = '\0';
	dir = opendir(uid_path);
	if (!dir)
		return 0;
	while ((de = readdir(dir))) {
		char path[MAX_PATH];
		char proc_path[MAX_PATH];
		char proc_cmd[MAX_LINE];
		char line[MAX_LINE];
		FILE *f;
		int pid, adj;

		if (strncmp(de->d_name, "pid_", 4))
			continue;
		pid = atoi(de->d_name + 4);
		if (pid <= 0)
			continue;
		snprintf(proc_path, sizeof(proc_path), "/proc/%d/oom_score_adj", pid);
		f = fopen(proc_path, "r");
		if (!f)
			continue;
		if (!fgets(line, sizeof(line), f)) {
			fclose(f);
			continue;
		}
		fclose(f);
		adj = atoi(line);
		pids++;
		unknown = 0;
		if (adj < *min_adj)
			*min_adj = adj;
		snprintf(path, sizeof(path), "/proc/%d/cmdline", pid);
		f = fopen(path, "rb");
		if (f) {
			size_t n = fread(proc_cmd, 1, sizeof(proc_cmd) - 1, f);
			fclose(f);
			proc_cmd[n] = '\0';
			for (size_t i = 0; i < n; i++)
				if (!proc_cmd[i])
					proc_cmd[i] = ' ';
			proc_cmd[strcspn(proc_cmd, "\r\n")] = '\0';
			if (is_protected_cmdline(proc_cmd))
				snprintf(cmd, cmd_len, "__PROTECTED__");
			else if (!cmd[0])
				snprintf(cmd, cmd_len, "%s", proc_cmd);
		}
	}
	closedir(dir);
	return pids && !unknown;
}

static int scan_apps(struct app *apps, int max_apps, unsigned long min_anon_mb)
{
	DIR *dir;
	struct dirent *de;
	int count = 0;
	unsigned long min_anon = min_anon_mb * 1024UL * 1024UL;

	dir = opendir(cgroup_root);
	if (!dir)
		return 0;
	while ((de = readdir(dir)) && count < max_apps) {
		char path[MAX_PATH];
		char stat_path[MAX_PATH];
		char cmd[MAX_LINE];
		unsigned long current, anon = 0, inactive_anon = 0;
		unsigned long refault = 0, activate = 0;
		int uid, min_adj;
		FILE *f;
		char line[MAX_LINE];

		if (strncmp(de->d_name, "uid_", 4))
			continue;
		uid = atoi(de->d_name + 4);
		if (uid < 10000)
			continue;
		snprintf(path, sizeof(path), "%s/%s", cgroup_root, de->d_name);
		if (join_path(stat_path, sizeof(stat_path), path,
			      "/memory.current"))
			continue;
		current = read_ulong(stat_path, 0);
		if (current < min_anon)
			continue;
		if (!scan_pid_group(path, &min_adj, cmd, sizeof(cmd)))
			continue;
		if (min_adj < 900 || !strcmp(cmd, "__PROTECTED__") ||
		    is_protected_cmdline(cmd))
			continue;
		if (join_path(stat_path, sizeof(stat_path), path, "/memory.stat"))
			continue;
		f = fopen(stat_path, "r");
		if (!f)
			continue;
		while (fgets(line, sizeof(line), f)) {
			if (sscanf(line, "anon %lu", &anon) == 1)
				continue;
			if (sscanf(line, "inactive_anon %lu", &inactive_anon) == 1)
				continue;
			if (sscanf(line, "workingset_refault_anon %lu", &refault) == 1)
				continue;
			if (sscanf(line, "workingset_activate_anon %lu", &activate) == 1)
				continue;
		}
		fclose(f);
		if (anon < min_anon)
			continue;
		apps[count].uid = uid;
		apps[count].anon = anon;
		apps[count].inactive_anon = inactive_anon;
		apps[count].current = current;
		apps[count].refault = refault;
		apps[count].activate = activate;
		apps[count].min_adj = min_adj;
		snprintf(apps[count].path, sizeof(apps[count].path), "%s", path);
		count++;
	}
	closedir(dir);
	return count;
}

static int policy_need(const struct config *cfg, const struct sample *s,
		       int *active)
{
	double gate;

	if (s->cpu_some >= cfg->cpu_busy)
		return 0;
	if (s->psi_full >= 0.40)
		return 0;
	if (*active) {
		if (s->mem_avail_pct >= cfg->high_pct) {
			*active = 0;
			return 0;
		}
		if (s->mem_avail_pct > cfg->low_pct &&
		    s->psi_some60 <= cfg->psi_stop) {
			*active = 0;
			return 0;
		}
		return 1;
	}
	if (s->mem_avail_pct >= cfg->high_pct)
		return 0;
	gate = cfg->psi_start * (s->screen_on ? 1.5 : 1.0);
	if (s->mem_avail_pct > cfg->low_pct && s->psi_some60 < gate)
		return 0;
	*active = 1;
	return 1;
}

static unsigned long app_score(const struct app *a, int tier)
{
	unsigned long anon_pages, cold;

	if (!a->anon)
		return 0;
	anon_pages = a->anon / 4096UL;
	cold = a->inactive_anon * 100UL / a->anon;
	if (tier == 1) {
		if (a->min_adj < 900 || cold < 50 ||
		    (anon_pages && a->refault > anon_pages / 2))
			return 0;
	} else {
		if (a->min_adj < 400 || cold < 70 ||
		    (anon_pages && a->refault > anon_pages / 8))
			return 0;
	}
	return (a->anon / 1024UL) * cold;
}

static int cooldown_active(const struct policy *p, int uid, uint64_t now)
{
	int i;

	for (i = 0; i < MAX_COOLDOWNS; i++)
		if (p->cooldowns[i].uid == uid &&
		    p->cooldowns[i].until_ms > now)
			return 1;
	return 0;
}

static void cooldown_set(struct policy *p, int uid, uint64_t until)
{
	int i, slot = 0;
	uint64_t oldest = UINT64_MAX;

	for (i = 0; i < MAX_COOLDOWNS; i++) {
		if (p->cooldowns[i].uid == uid) {
			slot = i;
			goto set;
		}
		if (p->cooldowns[i].until_ms < oldest) {
			oldest = p->cooldowns[i].until_ms;
			slot = i;
		}
	}
set:
	p->cooldowns[slot].uid = uid;
	p->cooldowns[slot].until_ms = until;
}

static struct decision policy_decide(struct policy *p, const struct config *cfg,
				     const struct sample *s, const struct app *apps,
				     int napps, uint64_t now)
{
	struct decision d = { .reason = "none" };
	const struct app *best = NULL;
	unsigned long best_score = 0;
	int best_tier = 0;
	int i;

	if (now < p->backoff_until_ms) {
		d.reason = "backoff";
		return d;
	}
	if (!policy_need(cfg, s, &p->active)) {
		d.reason = "no_pressure";
		return d;
	}
	if (now - p->window_start_ms >= (uint64_t)cfg->window_sec * 1000) {
		p->window_start_ms = now;
		p->window_spent_kb = 0;
		p->window_actions = 0;
	}
	if (p->window_actions >= cfg->max_actions ||
	    p->window_spent_kb + cfg->step_kb > cfg->window_kb) {
		d.reason = "budget";
		return d;
	}
	for (i = 0; i < napps; i++) {
		unsigned long score;

		if (cooldown_active(p, apps[i].uid, now))
			continue;
		score = app_score(&apps[i], 1);
		if (!score)
			goto secondary;
		if (!best || best_tier == 2 || score > best_score) {
			best = &apps[i];
			best_score = score;
			best_tier = 1;
		}
		continue;

secondary:
		if (!cfg->secondary_enabled ||
		    (s->screen_on && s->mem_avail_pct > cfg->low_pct &&
		     s->psi_some < cfg->psi_start * 3.0))
			continue;
		if (apps[i].anon < 64UL * 1024UL * 1024UL)
			continue;
		score = app_score(&apps[i], 2);
		if (score && (!best ||
			      (best_tier == 2 && score > best_score))) {
			best = &apps[i];
			best_score = score;
			best_tier = 2;
		}
	}
	if (!best) {
		d.reason = "no_candidate";
		return d;
	}
	d.act = 1;
	d.uid = best->uid;
	d.tier = best_tier;
	d.request_kb = best_tier == 2 ? cfg->secondary_step_kb :
				       cfg->step_kb;
	d.reason = best_tier == 2 ? "psi_secondary" :
		   (s->mem_avail_pct <= cfg->low_pct ? "low_mem" : "psi");
	return d;
}

static void policy_result(struct policy *p, const struct config *cfg,
			  int uid, unsigned long requested_kb,
			  unsigned long released_kb, uint64_t now)
{
	p->window_actions++;
	p->window_spent_kb += requested_kb;
	if (released_kb * 4 >= requested_kb) {
		stats.effective++;
		cooldown_set(p, uid, now + (uint64_t)cfg->app_cooldown_sec * 1000);
	} else {
		stats.ineffective++;
		cooldown_set(p, uid, now + (uint64_t)cfg->app_cooldown_sec * 2000);
	}
}

static int write_reclaim(const char *path, unsigned long kb)
{
	char pathname[MAX_PATH];
	char value[64];
	int fd;
	int len;
	ssize_t n;

	snprintf(pathname, sizeof(pathname), "%s/memory.reclaim", path);
	len = snprintf(value, sizeof(value), "%lu", kb * 1024UL);
	fd = open(pathname, O_WRONLY | O_CLOEXEC);
	if (fd < 0)
		return -1;
	do {
		n = write(fd, value, len);
	} while (n < 0 && errno == EINTR && !stop_requested);
	close(fd);
	return n == len ? 0 : -1;
}

static void log_line(const char *fmt, ...)
{
	va_list ap;
	char line[512];
	int len;

	if (!log_file)
		return;
	va_start(ap, fmt);
	len = vsnprintf(line, sizeof(line), fmt, ap);
	va_end(ap);
	if (len > 0)
		fprintf(log_file, "%s\n", line);
	fflush(log_file);
}

static void write_stats(void)
{
	char path[MAX_PATH], tmp[MAX_PATH];
	FILE *f;

	snprintf(path, sizeof(path), "%s/stats", state_dir);
	snprintf(tmp, sizeof(tmp), "%s/.stats.%d", state_dir, getpid());
	f = fopen(tmp, "w");
	if (!f)
		return;
	fprintf(f,
		"version=%s\n"
		"running=%d\n"
		"uptime_s=%llu\n"
		"scans=%lu\n"
		"actions=%lu\n"
		"effective=%lu\n"
		"ineffective=%lu\n"
		"write_fail=%lu\n"
		"requested_kb=%lu\n"
		"released_kb=%lu\n"
		"last_uid=%d\n"
		"last_requested_kb=%lu\n"
		"last_released_kb=%lu\n"
		"last_psi_some=%.2f\n"
		"last_mem_avail_pct=%.2f\n",
		VERSION, daemon_running,
		(unsigned long long)((now_ms() - stats.started_ms) / 1000),
		stats.scans, stats.actions, stats.effective, stats.ineffective,
		stats.write_fail, stats.requested_kb, stats.released_kb,
		stats.last_uid,
		stats.last_requested_kb, stats.last_released_kb,
		stats.last_psi_some, stats.last_mem_avail_pct);
	fclose(f);
	rename(tmp, path);
}

static void rotate_log(void)
{
	char path[MAX_PATH], old[MAX_PATH];
	struct stat st;

	snprintf(path, sizeof(path), "%s/reclaim.log", state_dir);
	if (stat(path, &st) == 0 && st.st_size > 128 * 1024) {
		if (join_path(old, sizeof(old), path, ".old"))
			return;
		rename(path, old);
		if (log_file)
			fclose(log_file);
		log_file = fopen(path, "a");
	}
}

static void sleep_ms(unsigned int ms)
{
	struct timespec ts = {
		.tv_sec = ms / 1000,
		.tv_nsec = (long)(ms % 1000) * 1000000L,
	};
	nanosleep(&ts, NULL);
}

static void on_signal(int sig)
{
	(void)sig;
	stop_requested = 1;
}

static int run_once(const struct config *cfg, int verbose)
{
	struct sample s;
	struct app apps[MAX_APPS];
	struct policy p;
	struct decision d;
	int napps;
	uint64_t now = now_ms();

	memset(&p, 0, sizeof(p));
	p.window_start_ms = now;
	stats.scans++;
	if (read_sample(&s))
		return -1;
	napps = scan_apps(apps, MAX_APPS, cfg->min_anon_mb);
	d = policy_decide(&p, cfg, &s, apps, napps, now);
	if (verbose)
		printf("sample avail=%.2f%% psi_some=%.2f psi_full=%.2f cpu=%.2f screen=%d apps=%d\n",
		       s.mem_avail_pct, s.psi_some, s.psi_full, s.cpu_some,
		       s.screen_on, napps);
	if (!d.act)
		return 0;
	if (verbose)
		printf("action uid=%d request_kb=%lu reason=%s\n",
		       d.uid, d.request_kb, d.reason);
	return 0;
}

static void protect_self(void)
{
	int fd = open("/proc/self/oom_score_adj", O_WRONLY | O_CLOEXEC);
	int ignored;

	if (fd >= 0) {
		(void)!write(fd, "-1000", 5);
		close(fd);
	}
	ignored = nice(5);
	(void)ignored;
}

static int run_daemon(const char *config_path)
{
	struct config cfg;
	struct policy p;
	struct sample s;
	struct app apps[MAX_APPS];
	struct decision d;
	uint64_t last_config = 0;
	uint64_t last_stats = 0;
	int napps;
	int rc = 0;

	memset(&p, 0, sizeof(p));
	memset(&stats, 0, sizeof(stats));
	stats.started_ms = now_ms();
	p.window_start_ms = stats.started_ms;
	parse_config(config_path, &cfg);
	if (!cfg.enabled)
		return 0;
	protect_self();
	rotate_log();
	while (!stop_requested) {
		uint64_t now = now_ms();
		unsigned long before, after, released;
		unsigned long requested;

		if (!owns_addon_role()) {
			rc = 1;
			break;
		}

		if (now - last_config > 2000) {
			parse_config(config_path, &cfg);
			last_config = now;
			if (!cfg.enabled)
				break;
		}
		if (read_sample(&s)) {
			sleep_ms(cfg.idle_ms);
			continue;
		}
		stats.scans++;
		stats.last_psi_some = s.psi_some;
		stats.last_mem_avail_pct = s.mem_avail_pct;
		if (!policy_need(&cfg, &s, &p.active)) {
			if (now - last_stats >= 30000) {
				write_stats();
				last_stats = now;
			}
			sleep_ms(cfg.idle_ms);
			continue;
		}
		napps = scan_apps(apps, MAX_APPS, cfg.min_anon_mb);
		d = policy_decide(&p, &cfg, &s, apps, napps, now);
		if (!d.act) {
			if (now - last_stats >= 30000) {
				write_stats();
				last_stats = now;
			}
			if (!strcmp(d.reason, "no_candidate"))
				sleep_ms(30000);
			else
				sleep_ms(cfg.active_ms);
			continue;
		}
		requested = d.request_kb;
		/* Find the selected app's path deterministically. */
		before = 0;
		for (int i = 0; i < napps; i++)
			if (apps[i].uid == d.uid) {
				char path[MAX_PATH];
				if (join_path(path, sizeof(path), apps[i].path,
					      "/memory.current"))
					continue;
				before = read_ulong(path, 0);
				if (stop_requested)
					goto done;
				if (!owns_addon_role()) {
					rc = 1;
					goto done;
				}
				if (write_reclaim(apps[i].path, requested)) {
				int err = errno;

				stats.actions++;
				stats.write_fail++;
				stats.requested_kb += requested;
				stats.last_uid = d.uid;
				stats.last_requested_kb = requested;
				stats.last_released_kb = 0;
				policy_result(&p, &cfg, d.uid, requested, 0, now);
				cooldown_set(&p, d.uid,
					     now + (uint64_t)cfg.app_cooldown_sec *
						     10 * 1000);
				p.fail_streak++;
				if (p.fail_streak >= 2) {
					p.active = 0;
					p.fail_streak = 0;
					p.backoff_until_ms = now + 300000;
				}
				log_line("uid=%d request_kb=%lu write_fail errno=%d reason=%s psi=%.2f avail=%.2f",
					 d.uid, requested, err, d.reason,
					 s.psi_some, s.mem_avail_pct);
				write_stats();
				last_stats = now;
				sleep_ms(cfg.active_ms);
				continue;
				}
				after = read_ulong(path, before);
				released = before > after ? (before - after) / 1024 : 0;
				stats.actions++;
				stats.requested_kb += requested;
				stats.released_kb += released;
				stats.last_uid = d.uid;
				stats.last_requested_kb = requested;
				stats.last_released_kb = released;
				policy_result(&p, &cfg, d.uid, requested, released, now);
				if (d.tier == 2)
					cooldown_set(&p, d.uid,
						     now + (uint64_t)cfg.secondary_cooldown_sec *
							     1000);
				p.fail_streak = 0;
				log_line("uid=%d request_kb=%lu release_kb=%lu reason=%s psi=%.2f avail=%.2f",
					 d.uid, requested, released, d.reason,
					 s.psi_some, s.mem_avail_pct);
				write_stats();
				last_stats = now;
				break;
			}
		if (!strcmp(d.reason, "no_candidate"))
			sleep_ms(30000);
		else
			sleep_ms(cfg.active_ms);
	}
	done:
	write_stats();
	if (log_file)
		fclose(log_file);
	return rc;
}

static int run_replay(const char *path, const struct config *cfg)
{
	FILE *f = fopen(path, "r");
	char line[512];
	struct policy p;
	int actions = 0;

	if (!f)
		return -1;
	memset(&p, 0, sizeof(p));
	p.window_start_ms = 0;
	while (fgets(line, sizeof(line), f)) {
		double avail, psi, full, cpu;
		unsigned long anon_mb, release_mb;
		int adj, screen, uid;
		unsigned long long t;
		struct sample s;
		struct app app;
		struct decision d;

		if (line[0] == '#' ||
		    sscanf(line, "%llu,%lf,%lf,%lf,%lf,%d,%d,%lu,%d,%lu",
					      &t, &avail, &psi, &full, &cpu,
					      &screen, &uid, &anon_mb, &adj,
					      &release_mb) != 10)
			continue;
		s.mem_avail_pct = avail;
		s.psi_some = psi;
		s.psi_some60 = psi;
		s.psi_full = full;
		s.cpu_some = cpu;
		s.screen_on = screen;
		memset(&app, 0, sizeof(app));
		app.uid = uid;
		app.anon = anon_mb * 1024;
		app.inactive_anon = app.anon * 3 / 4;
		app.current = app.anon;
		app.min_adj = adj;
		snprintf(app.path, sizeof(app.path), "/tmp/test");
		d = policy_decide(&p, cfg, &s, &app, 1, t);
		if (d.act) {
			unsigned long req = d.request_kb;
			unsigned long rel = release_mb > 0 ? release_mb * 1024 : 0;
			policy_result(&p, cfg, d.uid, req, rel, t);
			actions++;
			printf("t=%llu act uid=%d req_kb=%lu rel_kb=%lu reason=%s\n",
			       t, d.uid, req, rel, d.reason);
		}
	}
	fclose(f);
	printf("actions=%d\n", actions);
	return 0;
}

static int self_test(void)
{
	struct config cfg;
	struct policy p;
	struct sample s;
	struct app app;
	int failures = 0;
	int actions;

	default_config(&cfg);
	cfg.enabled = 1;
	memset(&s, 0, sizeof(s));
	memset(&app, 0, sizeof(app));
	app.uid = 10001;
	app.anon = 200 * 1024;
	app.inactive_anon = 150 * 1024;
	app.current = app.anon;
	app.min_adj = 900;
	memset(&p, 0, sizeof(p));
	s.mem_avail_pct = 30;
	s.psi_some = 0.05;
	s.psi_some60 = 0.05;
	if (policy_decide(&p, &cfg, &s, &app, 1, 1000).act)
		failures++;
	s.mem_avail_pct = 6;
	s.psi_some = 0.80;
	s.psi_some60 = 0.80;
	if (!policy_decide(&p, &cfg, &s, &app, 1, 2000).act)
		failures++;
	memset(&p, 0, sizeof(p));
	policy_result(&p, &cfg, 10001, cfg.step_kb, 0, 2000);
	if (policy_decide(&p, &cfg, &s, &app, 1, 3000).act)
		failures++;
	app.min_adj = 0;
	memset(&p, 0, sizeof(p));
	if (policy_decide(&p, &cfg, &s, &app, 1, 5000).act)
		failures++;
	s.cpu_some = 40;
	app.min_adj = 900;
	if (policy_decide(&p, &cfg, &s, &app, 1, 6000).act)
		failures++;
	s.cpu_some = 0;
	s.psi_some = 0.05;
	s.psi_some60 = 0.05;
	s.mem_avail_pct = 20;
	if (policy_decide(&p, &cfg, &s, &app, 1, 7000).act)
		failures++;
	actions = 0;
	memset(&p, 0, sizeof(p));
	cfg.app_cooldown_sec = 0;
	s.mem_avail_pct = 6;
	s.psi_some = 0.8;
	s.psi_some60 = 0.8;
	for (int i = 0; i < 20; i++) {
		struct decision d = policy_decide(&p, &cfg, &s, &app, 1,
						  8000 + i * 1000);
		if (d.act) {
			actions++;
			policy_result(&p, &cfg, app.uid, d.request_kb,
				      d.request_kb, 8000 + i * 1000);
		}
	}
	if (actions != (int)cfg.max_actions)
		failures++;
	printf("self-test %s actions=%d failures=%d\n",
	       failures ? "FAIL" : "PASS", actions, failures);
	return failures ? 1 : 0;
}

static void usage(const char *argv0)
{
	fprintf(stderr,
		"usage: %s --daemon [--config PATH] [--state DIR]\n"
		"       %s --once [--config PATH] [--state DIR]\n"
		"       %s --status [--state DIR]\n"
		"       %s --replay CSV [--config PATH]\n"
		"       %s --self-test\n",
		argv0, argv0, argv0, argv0, argv0);
}

int main(int argc, char **argv)
{
	const char *mode = NULL;
	const char *config_path = "/data/adb/pulse-kernel-addon/reclaim.conf";
	const char *replay_path = NULL;
	struct config cfg;
	int i;

	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "--daemon") || !strcmp(argv[i], "--once") ||
		    !strcmp(argv[i], "--status") || !strcmp(argv[i], "--self-test"))
			mode = argv[i];
		else if (!strcmp(argv[i], "--replay") && i + 1 < argc)
			mode = argv[i], replay_path = argv[++i];
		else if (!strcmp(argv[i], "--config") && i + 1 < argc)
			config_path = argv[++i];
		else if (!strcmp(argv[i], "--state") && i + 1 < argc)
			state_dir = argv[++i];
		else {
			usage(argv[0]);
			return 2;
		}
	}
	if (!mode) {
		usage(argv[0]);
		return 2;
	}
	if (!strcmp(mode, "--self-test"))
		return self_test();
	parse_config(config_path, &cfg);
	if (!strcmp(mode, "--replay"))
		return run_replay(replay_path, &cfg);
	if (!strcmp(mode, "--once"))
		return run_once(&cfg, 1);
	if (!strcmp(mode, "--status")) {
		char path[MAX_PATH];
		FILE *f;
		char line[MAX_LINE];

		snprintf(path, sizeof(path), "%s/stats", state_dir);
		f = fopen(path, "r");
		if (!f) {
			printf("running=0\n");
			return 0;
		}
		while (fgets(line, sizeof(line), f))
			fputs(line, stdout);
		fclose(f);
		return 0;
	}
	if (!strcmp(mode, "--daemon")) {
		int lock_fd;

		if (!cfg.enabled)
			return 0;
		signal(SIGTERM, on_signal);
		signal(SIGINT, on_signal);
		if (mkdir(state_dir, 0755) && errno != EEXIST) {
			perror("reclaim state directory");
			return 1;
		}
		lock_fd = lock_daemon();
		if (lock_fd < 0) {
			perror("reclaim daemon lock");
			return 1;
		}
		if (claim_addon_role()) {
			perror("reclaim ownership");
			close(lock_fd);
			return 1;
		}
		{
			char path[MAX_PATH], pid[32];
			FILE *f;
			snprintf(path, sizeof(path), "%s/reclaim.log", state_dir);
			log_file = fopen(path, "a");
			snprintf(path, sizeof(path), "%s/pulse-reclaim.pid", state_dir);
			f = fopen(path, "w");
			if (f) {
				snprintf(pid, sizeof(pid), "%d\n", getpid());
				fputs(pid, f);
				fclose(f);
			}
		}
		daemon_running = 1;
		i = run_daemon(config_path);
		daemon_running = 0;
		write_stats();
		{
			char path[MAX_PATH];
			snprintf(path, sizeof(path), "%s/pulse-reclaim.pid", state_dir);
			unlink(path);
		}
		if (addon_claimed && owns_addon_role() && write_owner("none\n")) {
			perror("release reclaim ownership");
			i = 1;
		}
		close(lock_fd);
		return i;
	}
	return 2;
}

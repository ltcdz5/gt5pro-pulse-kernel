import hashlib
import sys
import zipfile

path = sys.argv[1]
with zipfile.ZipFile(path) as archive:
    assert archive.testzip() is None
    script = archive.read("anykernel.sh").decode()
    payload = archive.read("pulse2-boot.img")

required = [
    "do.devicecheck=0",
    "is_oplus_platform",
    "Oplus platform: detected",
    "Android: $android_release",
    "Target boot Linux:",
    "kernel_release_at_least",
    "Warning: $partition_name SHA-256 is $current",
]
for text in required:
    assert text in script, text

for text in [
    "sys.boot_completed",
    "ro.product.model) = RMX3888",
    "Unsupported running kernel release.",
    "Unexpected $partition_name partition size.",
    "Boot image mismatch",
]:
    assert text not in script, text

assert hashlib.sha256(payload).hexdigest() == "2d55e7b0a33fa671ee8519378cf7645055fa4498f0201bc0983b288268efdc88"
print("STATIC_RELAXED_AK3_PASS")

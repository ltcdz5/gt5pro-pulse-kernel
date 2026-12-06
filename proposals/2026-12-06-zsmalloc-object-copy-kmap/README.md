# zsmalloc 对象复制映射 API 迁移

- 状态：候选补丁，等待合入
- 日期：2026-12-06
- 基线：Pulse2 r93 / Linux 6.1.157 / SM8650
- 补丁：[0001-mm-zsmalloc-use-kmap-local-page-in-object-copy.patch](./0001-mm-zsmalloc-use-kmap-local-page-in-object-copy.patch)

## 应用方式

在 6.1.157 源码树根目录执行：

```sh
patch -p1 < /path/to/0001-mm-zsmalloc-use-kmap-local-page-in-object-copy.patch
```

## 结论

`zs_object_copy()` 在 zsmalloc 压缩迁移时负责把对象从旧页面复制到新页面。
对象跨越页边界时，该函数会临时映射源页和目标页。当前实现仍使用
`kmap_atomic()` / `kunmap_atomic()`；本补丁把该函数内的 5 组映射和
解除映射调用迁移到 `kmap_local_page()` / `kunmap_local()`。

这是一项接口维护型改动，不改变复制算法、页边界处理或调用顺序，也不承诺
可测量的性能收益。价值在于减少对旧 atomic kmap API 的依赖，使这一路径与
内核其他已迁移到 local kmap 的代码保持一致。

## 改动范围

| 文件 | 改动 |
|---|---|
| `mm/zsmalloc.c` | `zs_object_copy()` 的映射 API 迁移，并同步更新函数内说明 |

## 行为保持

- 保留源页和目标页的嵌套映射。
- 保留 `kunmap_local()` 必须按映射逆序调用的约束。
- 不改变跨页对象的复制流程、页边界判断或错误处理。

## 验证边界

- `git diff --check` 通过。
- 补丁已针对 r93 `kernel/common/mm/zsmalloc.c` 做 `patch --dry-run`。
- 本次未执行内核编译、KUnit、真机启动或性能测试；这些验证应在下游构建和
  设备测试流程中完成。

## 回退

反向应用补丁即可。没有配置、kABI、导出符号或设备侧状态需要恢复。

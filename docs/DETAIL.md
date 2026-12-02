# 小说阀门

把长篇连载的"阀门"变成 DSH 工具。装好后，代理可以直接调用检查与冻结，不必每次手写 PowerShell。

## 工具

| 工具 | 作用 |
|---|---|
| `novel_valves_check` | 运行阀门脚本：`chapter` 单章机械门、`ledger` 账本、`locked` 已发布哈希、`backfill` 补圆闭环、`delivery` 全部 |
| `novel_valves_freeze` | 把章节号数组按当前内容写入 `已发布章节锁.json`（SHA256 基线） |

## 用法

```
novel_valves_check  action: "delivery"
novel_valves_check  action: "chapter"  path: "D:\\Novel\\《我能看见宝贝》\\章节\\第100章 突围.md"
novel_valves_freeze chapters: [40, 41, 42]
```

## 依赖的项目结构

插件默认根目录可在 `cordis.patch.yml` 的 `config.root` 修改，项目需包含：

```
工具/章节审查/check_chapter.ps1
工具/章节审查/check_ledger.ps1
工具/章节审查/check_locked.ps1
工具/章节审查/check_backfill.ps1
工具/章节审查/交付检查.ps1
工具/章节审查/已发布章节锁.json
章节/*.md
```

## 限制

- 检查脚本是项目自带的 PowerShell，插件只负责调用与汇总输出；
- `冻结`会直接改写锁定清单，调用前应确认该批章节已经通过检查；
- 工具输出超过 8000 字符会截断，完整内容仍可用脚本单独跑。

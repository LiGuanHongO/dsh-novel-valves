# 小说阀门（dsh-novel-valves）

把长篇连载的"阀门"做成 DeepSeek Harness 插件：机械门、账本一致性、已发布冻结、补圆闭环、交付检查。

适用于任何长篇小说项目——不绑定某一本书。

## 安装

直接从 GitHub 安装（不需要 npm）：

```powershell
dsh plugin add --profile desktop https://github.com/LiGuanHongO/dsh-novel-valves
```

或在 DSH Desktop 的 **设置 → 插件 → 添加插件** 选择本目录。

## 初始化一本新书

```js
novel_valves_init  root: "D:\\Novel\\我的小说"  book: "我的小说"
```

会生成：

```
章节/
工具/章节审查/check_chapter.ps1
工具/章节审查/check_ledger.ps1
工具/章节审查/check_locked.ps1
工具/章节审查/check_backfill.ps1
工具/章节审查/交付检查.ps1
工具/章节审查/已发布章节锁.json
工具/章节审查/审查阀门.md
工具/设定画布/账本.json
审核/
```

## 工具

| 工具 | 说明 |
|---|---|
| `novel_valves_init` | 初始化项目结构（不覆盖已有文件） |
| `novel_valves_check` | `chapter` / `ledger` / `locked` / `backfill` / `delivery` |
| `novel_valves_freeze` | 把章节号写入 SHA256 锁定清单 |

## 规则（每个项目可改脚本）

1. 每章 ≥2000 字（阈值在 `check_chapter.ps1` 里改）；
2. 已发布章节一个字不许改，改动即 FAIL；
3. 数字/编号/时间/伤情以 `账本.json` 为准；
4. 已发布章的问题只能在后续章节"补圆"，并登记四件套；
5. 交付前 `delivery` 全 PASS。

## 依赖

- Windows PowerShell 5.1（脚本用 `.ps1`）；
- DSH 0.2.x（Host 插件，`ctx.tools.register`）。

## 许可

MIT

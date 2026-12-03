# 上传 DSH 插件的踩坑记录（2026-12）

> 每次发布插件前先读这份。下面每条都是实际踩过的，不是理论。

## 一、awesome-dsh-plugin（社区精选清单）

**它的 README 是脚本生成的，禁止手改。** CI 会直接 FAIL：

> This pull request changes a plugin row in the generated READMEs but adds or changes no file under data/plugins/

正确做法：只提交一个数据文件

```
data/plugins/<owner>__<repo>.yml
```

格式（照抄，别加注释）：

```yaml
url: https://github.com/owner/repo
name: owner/repo
category: workflow
description:
  en: 'One line, ends with a period.'
  zh: '一句话，以句号结尾。'
```

- `category` 只能取：`agi ui tools workflow memory themes models sessions voice docs skills security remote fun usage identity wsl browser vision notifications development markets`
- `description.en` 必填、单行、**以句号结尾**
- `description.zh` 可选，不写维护者会补
- `icon` 可选，**必须是 png/jpg/webp 位图**，SVG 不收
- `tarball` 可选，指向 GitHub Release 附件

**CI 判定逻辑**：diff 里有 `data/plugins` 改动 → 直接过；只有 README 改动 → FAIL。

## 二、npm

- 国内 IP 访问 npmjs.com 会被反爬拦截（“访问暂时受限”），**不是封号**；
- 解决：换手机热点 / 代理 / VPN；
- 镜像 `registry.npmmirror.com` **只能装不能发**，发布必须显式 `--registry=https://registry.npmjs.org`；
- npm 不是必需品：`dsh plugin add <git url>` 可以直接装 GitHub 仓库。

## 三、GitHub 网络

- `github.com:443` 的 git push 可能超时，但 `api.github.com` 通常可达；
- 推送失败时不要反复重试，改走 **Git Data API**：
  1. 取上游 `git/ref/heads/main` → base commit/tree
  2. `POST /git/blobs` 写文件内容
  3. `POST /git/trees`（`base_tree` + 新文件）
  4. `POST /git/commits`（parent=base）
  5. `PATCH /git/refs/heads/main`（force）
- 这样 PR 的 diff 只包含你要加的文件。

## 四、大文件陷阱

- awesome-dsh-plugin 的 README 约 5MB，**不要用 Contents API 改它**：一次错误的 base64 编码把文件写成了 19MB 空壳；
- 大文件一律用 Git Data API，或干脆不碰（生成文件交给 CI/维护者）。

## 五、gh CLI 登录

- 浏览器登录 ≠ 命令行登录；
- 用 device flow：`gh auth login --web`，把一次性代码给用户；
- 必须固定 `GH_CONFIG_DIR`，否则可能出现“显示登录成功但 `gh auth status` 未登录”；
- 删除仓库需要额外 scope：`gh auth login -s delete_repo`，默认没有；
- GCM（git 凭据管理器）里的 token 与 gh 的 token 是两套，别混用。

## 六、插件包本身的硬要求

- `package.json` 必须有 `dsh.bundle.patch`，patch 里 `insert` 一个 row；
- `exports` 暴露 `./locale/*.json` 与 `./icon`；
- `locale/zh.json`、`locale/en.json` 里写 `meta.title` / `meta.description`；
- 图标 ≤256KiB，SVG/PNG/JPEG/WebP 均可（但社区清单只收位图）；
- 工具注册：`ctx.tools.register(defineTool({...}))`，`output.render` 必须返回 **content 数组**（`[{ type:'text', text }]`），返回字符串会报 `content.some is not a function`；
- PowerShell 子进程输出要设 `[Console]::OutputEncoding=UTF8`，否则中文乱码；
- 脚本拷贝到 TEMP 时要**去掉原有 BOM 再加一个**，双 BOM 会导致 `param` 解析失败。

## 七、发布前检查清单

- [ ] `dsh plugin add <git url>` 能装（本地验证过）
- [ ] `locale` 中英文齐全，标题/描述不是模板文案
- [ ] 图标是位图（如需上社区清单）
- [ ] README 里写清安装命令与依赖（Windows PowerShell）
- [ ] GitHub Topics：`dsh-plugin` 必加
- [ ] 发 Release（便于 tarball 与版本引用）
- [ ] 社区清单只提交 `data/plugins/*.yml`，**绝不手改 README**
- [ ] PR 创建后查 `gh pr checks`，`check` 必须 PASS 再等人审

## 八、提交后

- CI `check` PASS、`Submission gate` PASS → 等维护者人工审核；
- 被关闭最常见原因：只收 npm 包 / 描述与实现不符；
- 被要求改：直接在 fork 的 main 上补 commit，PR 自动更新，不要另开 PR。

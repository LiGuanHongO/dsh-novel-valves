// DSH Host plugin: 小说阀门
// 工具：novel_valves_check（跑阀门脚本）、novel_valves_freeze（冻结已发布章节）
import { spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

export const name = 'novel-valves'
export const inject = ['tools']

const DEFAULT_ROOT = 'D:\\Novel\\《我能看见宝贝》'

const ACTIONS = {
  chapter: { script: 'check_chapter.ps1', label: '章节机械门' },
  ledger: { script: 'check_ledger.ps1', label: '账本校验' },
  locked: { script: 'check_locked.ps1', label: '已发布章节锁定' },
  backfill: { script: 'check_backfill.ps1', label: '补圆闭环' },
  delivery: { script: '交付检查.ps1', label: '交付检查' },
}

function utf8BomCopy(source) {
  const dir = join(tmpdir(), 'dsh-novel-valves')
  mkdirSync(dir, { recursive: true })
  const target = join(dir, 'run-' + Date.now() + '-' + Math.random().toString(16).slice(2) + '.ps1')
  const text = readFileSync(source, 'utf8').replace(/^\uFEFF+/, '')
  writeFileSync(target, '\uFEFF' + text, 'utf8')
  return target
}

function psQuote(value) {
  return "'" + String(value).replace(/'/g, "''") + "'"
}

function runPowerShell(args) {
  const exe = (process.env.SystemRoot || 'C:\\Windows') + '\\System32\\WindowsPowerShell\\v1.0\\powershell.exe'
  const result = spawnSync(exe, ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', args], {
    encoding: 'utf8',
    windowsHide: true,
    maxBuffer: 8 * 1024 * 1024,
  })
  return {
    code: result.status === null ? (result.error ? 1 : 0) : result.status,
    stdout: result.stdout || '',
    stderr: (result.stderr || '') + (result.error ? '[spawn error] ' + result.error.message : ''),
  }
}

function readOut(path) {
  if (!existsSync(path)) return ''
  let text = readFileSync(path, 'utf8')
  if (text.charCodeAt(0) === 0xfeff) text = text.slice(1)
  return text
}

function truncate(text, limit = 8000) {
  return text.length > limit ? text.slice(0, limit) + '\n[输出已截断，共 ' + text.length + ' 字符]' : text
}

function check(action, root, chapterPath) {
  const entry = ACTIONS[action]
  if (!entry) throw new Error('未知 action: ' + action)
  const scriptPath = join(root, '工具', '章节审查', entry.script)
  if (!existsSync(scriptPath)) throw new Error('找不到脚本: ' + scriptPath)
  const tmpScript = utf8BomCopy(scriptPath)
  let parts = ['&', psQuote(tmpScript)]
  if (action === 'chapter') {
    if (!chapterPath) throw new Error('chapter 动作需要 path（章节文件绝对路径）')
    parts.push('-Path', psQuote(chapterPath))
  } else {
    parts.push('-Root', psQuote(root))
  }
  const command = '[Console]::OutputEncoding=[System.Text.Encoding]::UTF8; ' + parts.join(' ')
  const result = runPowerShell(command)
  const output = result.stdout.trim() || '(无输出)'
  const errors = result.stderr.trim()
  return '【' + entry.label + '】退出码=' + result.code + '\n' + output + (errors ? '\n[stderr]\n' + errors : '')
}

function freeze(root, chapters) {
  const lockPath = join(root, '工具', '章节审查', '已发布章节锁.json')
  if (!existsSync(lockPath)) throw new Error('找不到锁定清单: ' + lockPath)
  const lock = JSON.parse(readFileSync(lockPath, 'utf8'))
  const known = new Set(lock.章节.map((x) => x.章))
  const dir = join(root, '章节')
  const lines = []
  for (const n of chapters) {
    const prefix = '第' + String(n).padStart(3, '0') + '章'
    const file = readdirSync(dir).find((f) => f.startsWith(prefix) && f.endsWith('.md'))
    if (!file) { lines.push('跳过 ' + prefix + '：文件不存在'); continue }
    const base = file.replace(/\.md$/, '')
    if (known.has(base)) { lines.push('已锁定 ' + base); continue }
    const buf = readFileSync(join(dir, file))
    const sha = createHash('sha256').update(buf).digest('hex').toUpperCase()
    lock.章节.push({ 章: base, 文件: file, SHA256: sha, 字节: buf.length })
    known.add(base)
    lines.push('冻结 ' + base + ' ' + sha.slice(0, 16) + '…')
  }
  lock.锁定日期 = new Date().toISOString().slice(0, 10)
  writeFileSync(lockPath, JSON.stringify(lock, null, 2) + '\n', 'utf8')
  return lines.join('\n') + '\n锁定总数=' + lock.章节.length
}

const ASSETS = join(import.meta.dirname, 'assets')

function initProject(root, bookName) {
  const dirs = [
    join(root, '章节'),
    join(root, '工具', '章节审查'),
    join(root, '工具', '设定画布'),
    join(root, '审核'),
  ]
  for (const dir of dirs) mkdirSync(dir, { recursive: true })

  const scriptDir = join(root, '工具', '章节审查')
  const made = []
  for (const file of readdirSync(join(ASSETS, 'scripts'))) {
    const target = join(scriptDir, file)
    if (!existsSync(target)) {
      copyFileSync(join(ASSETS, 'scripts', file), target)
      made.push('工具/章节审查/' + file)
    }
  }

  const lockPath = join(scriptDir, '已发布章节锁.json')
  if (!existsSync(lockPath)) {
    writeFileSync(lockPath, JSON.stringify({ 说明: '已发布章节锁定：任何改动即视为破坏已发布内容', 锁定日期: '', 章节: [] }, null, 2) + '\n', 'utf8')
    made.push('工具/章节审查/已发布章节锁.json')
  }

  const ledgerPath = join(root, '工具', '设定画布', '账本.json')
  if (!existsSync(ledgerPath)) {
    writeFileSync(ledgerPath, JSON.stringify({
      说明: '全书事实账本（机器校验用）。改设定/改数字必须同步这里。',
      时间线: { 起始: '第001章=第1天', 锚点: [], 单调校验范围: [1, 9999] },
      钱账: { 里程碑: [], 禁用写法: [], 命金: {} },
      伤情: [],
      道具: [],
      编号: [],
      禁用组合: []
    }, null, 2) + '\n', 'utf8')
    made.push('工具/设定画布/账本.json')
  }

  const statePath = join(root, '章节', '_状态追踪.md')
  if (!existsSync(statePath)) {
    writeFileSync(statePath, '# 状态追踪\n\n| 章 | 时间 | 地点 | 关键数据 | 同伴 | 关系 | 收/埋 | 下一章 |\n|---|---|---|---|---|---|---|---|\n', 'utf8')
    made.push('章节/_状态追踪.md')
  }

  const valvePath = join(scriptDir, '审查阀门.md')
  if (!existsSync(valvePath)) {
    writeFileSync(valvePath, '# 章节审查阀门\n\n1. 写前：查《错误档案》写前必看；查《设定依赖图》上一章停在哪。\n2. 写章：字数达标、短段落、幽默密度。\n3. 写完：跑 `check_chapter.ps1`，FAIL=0 才算过。\n4. 每 5 章：跨章深审（时间线、钱账、伤情、道具、认知）。\n5. 发布前：检查单通过后 `novel_valves_freeze` 冻结。\n6. 已发布章：禁止改动；发现问题走补圆。\n', 'utf8')
    made.push('工具/章节审查/审查阀门.md')
  }

  return '已初始化《' + (bookName || '未命名') + '》\n' + (made.length ? made.map((x) => '+ ' + x).join('\n') : '(结构已存在，未新增文件)') + '\n根目录：' + root
}

export function apply(ctx, config) {
  const defaultRoot = (config && config.root) || DEFAULT_ROOT

  ctx.tools.register({
    name: 'novel_valves_init',
    description: '为一本新小说初始化标准结构（章节/工具/审核/账本/锁定清单），并把阀门脚本复制进去。已存在的文件不会被覆盖。',
    parameters: {
      type: 'object',
      properties: {
        root: { type: 'string', description: '小说项目根目录（不存在会自动创建）' },
        book: { type: 'string', description: '书名，仅用于初始化提示' }
      },
      required: ['root'],
      additionalProperties: false
    },
    output: {
      schema: { type: 'string' },
      render(_args, value) { return [{ type: 'text', text: value }] }
    },
    async execute(args) {
      return initProject(args.root, args.book)
    }
  })

  ctx.tools.register({
    name: 'novel_valves_check',
    description: '运行小说的阀门检查：章节机械门、账本一致性、已发布章节锁定、补圆闭环、整体交付检查。返回脚本退出码与完整输出。',
    parameters: {
      type: 'object',
      properties: {
        action: {
          type: 'string',
          enum: ['chapter', 'ledger', 'locked', 'backfill', 'delivery'],
          description: 'chapter=单章机械门（需 path）；ledger=账本；locked=已发布哈希；backfill=补圆四件套；delivery=全部阀门'
        },
        path: { type: 'string', description: '单章文件的绝对路径，仅 chapter 动作需要' },
        root: { type: 'string', description: '小说项目根目录，默认使用插件配置' }
      },
      required: ['action'],
      additionalProperties: false
    },
    output: {
      schema: { type: 'string' },
      render(_args, value) { return [{ type: 'text', text: value }] }
    },
    async execute(args) {
      return truncate(check(args.action, args.root || defaultRoot, args.path))
    }
  })

  ctx.tools.register({
    name: 'novel_valves_freeze',
    description: '把指定章节按当前内容写入已发布锁定清单（SHA256 基线）。发布前检查通过后立即调用，之后这些章节不可再改。',
    parameters: {
      type: 'object',
      properties: {
        chapters: {
          type: 'array',
          items: { type: 'integer' },
          description: '要冻结的章节号，例如 [40, 41, 42]'
        },
        root: { type: 'string', description: '小说项目根目录，默认使用插件配置' }
      },
      required: ['chapters'],
      additionalProperties: false
    },
    output: {
      schema: { type: 'string' },
      render(_args, value) { return [{ type: 'text', text: value }] }
    },
    async execute(args) {
      return freeze(args.root || defaultRoot, args.chapters)
    }
  })
}

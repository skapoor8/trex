import { existsSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { trexLuaDir, useRexHarness } from '../common/harness.js'
import { command } from '../common/test-utils.js'

interface WorktreeResult {
  repo: string
  repo_name: string
  branch: string
  path: string
  window_id: string | null
}

describe('trex Rex Lua plugin', () => {
  const getHarness = useRexHarness()

  it('passes rex config check and registers default key sequences and actions', async () => {
    const harness = getHarness()
    const { result, report } = await harness.configCheck()

    expect(result.code, result.stderr).toBe(0)
    expect(report.exists).toBe(true)
    expect(report.path).toBe(harness.initLuaPath)
    expect(report.diagnostics).toEqual([])
    expect(report.bindings).toBe(11)

    const actionNames = report.actions.map((action) => action.name)
    expect(actionNames).toEqual(
      expect.arrayContaining(['trex_ping', 'trex_shortcuts', 'trex_new_tab', 'trex_new_worktree']),
    )

    const ping = report.actions.find((action) => action.name === 'trex_ping')
    expect(ping).toMatchObject({
      name: 'trex_ping',
      kind: 'lua',
      title: 'trex: Ping',
      category: 'trex',
    })
    expect(ping?.source).toContain(join(trexLuaDir, 'trex/init.lua'))
  })

  it('executes trex_ping via rex do --action and returns pong', async () => {
    const harness = getHarness()
    const { value } = await harness.doAction<string>('trex_ping')

    expect(value).toBe('pong')
  })

  it('executes trex_shortcuts with select="trex_ping" and returns pong', async () => {
    const harness = getHarness()
    const { value } = await harness.doAction<string>('trex_shortcuts', ['select=trex_ping'])

    expect(value).toBe('pong')
  })

  it('respects custom prefix and override_new_tab=false without mutating defaults', async () => {
    const harness = getHarness()
    harness.writeInitLua(`require("trex").setup({ prefix = "ctrl+a", override_new_tab = false })\n`)

    const { result, report } = await harness.configCheck()
    expect(result.code, result.stderr).toBe(0)
    expect(report.diagnostics).toEqual([])
    expect(report.bindings).toBe(10)

    const { value } = await harness.doEval<{ configured: string; defaultPrefix: string }>(`
      local trex = require("trex")
      local cfg = trex.setup({ prefix = "ctrl+a", override_new_tab = false })
      return {
        configured = cfg.prefix,
        defaultPrefix = trex.defaults.prefix,
      }
    `)

    expect(value).toEqual({
      configured: 'ctrl+a',
      defaultPrefix: 'ctrl+b',
    })
  })

  it('creates a real git worktree via rex do --action trex_new_worktree', async () => {
    const harness = getHarness()
    const tempBase = realpathSync(mkdtempSync(join(tmpdir(), 'trex-wt-e2e-')))
    const repoDir = join(tempBase, 'sample-repo')
    const worktreeRoot = join(tempBase, 'worktrees')

    try {
      const init = await command('git', ['init', '-b', 'main', repoDir])
      expect(init.code, init.stderr).toBe(0)

      writeFileSync(join(repoDir, 'README.md'), '# sample\n', 'utf8')
      const add = await command('git', ['-C', repoDir, 'add', 'README.md'])
      expect(add.code, add.stderr).toBe(0)

      const commit = await command('git', [
        '-C',
        repoDir,
        '-c',
        'user.name=E2E',
        '-c',
        'user.email=e2e@example.test',
        'commit',
        '-qm',
        'initial',
      ])
      expect(commit.code, commit.stderr).toBe(0)

      const { value } = await harness.doAction<WorktreeResult>('trex_new_worktree', [
        `repo=${repoDir}`,
        'branch=feature/demo',
        `worktree_root=${worktreeRoot}`,
        'open_tab=false',
      ])

      const expectedPath = join(worktreeRoot, 'sample-repo', 'feature-demo')
      expect(value).toMatchObject({
        repo: repoDir,
        repo_name: 'sample-repo',
        branch: 'feature/demo',
        path: expectedPath,
      })
      expect(existsSync(expectedPath)).toBe(true)

      const wtList = await command('git', ['-C', repoDir, 'worktree', 'list', '--porcelain'])
      expect(wtList.code, wtList.stderr).toBe(0)
      expect(wtList.stdout).toContain(`worktree ${expectedPath}`)
      expect(wtList.stdout).toContain('branch refs/heads/feature/demo')
    } finally {
      rmSync(tempBase, { recursive: true, force: true })
    }
  })

  it('fails cleanly when trex_new_worktree targets a non-git directory', async () => {
    const harness = getHarness()
    const nonGitDir = realpathSync(mkdtempSync(join(tmpdir(), 'trex-nongit-e2e-')))

    try {
      const res = await harness.rex([
        'do',
        harness.initLuaPath,
        '--action',
        'trex_new_worktree',
        `repo=${nonGitDir}`,
        'branch=feature/fail',
        'open_tab=false',
        '--json',
      ])
      expect(res.code).not.toBe(0)
      expect(res.stderr + res.stdout).toMatch(/Not a git repository/i)
    } finally {
      rmSync(nonGitDir, { recursive: true, force: true })
    }
  })

  it('reports syntax errors via rex config check with non-zero exit', async () => {
    const harness = getHarness()
    harness.writeInitLua('local broken = (\n', { injectPackagePath: false })

    const { result, report } = await harness.configCheck()
    expect(result.code).not.toBe(0)
    expect(report.diagnostics.length).toBeGreaterThan(0)
  })
})

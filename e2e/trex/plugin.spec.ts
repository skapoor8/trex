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
    expect(report.bindings).toBe(50)
    expect(report.modes).toBe(2)

    const actionNames = report.actions.map((action) => action.name)
    expect(actionNames).toEqual(
      expect.arrayContaining([
        'trex_ping',
        'trex_shortcuts',
        'trex_resize_mode',
        'trex_switch_tab',
        'trex_switch_group',
        'trex_new_tab',
        'trex_close_tab',
        'trex_new_worktree',
      ]),
    )

    const ping = report.actions.find((action) => action.name === 'trex_ping')
    expect(ping).toMatchObject({
      name: 'trex_ping',
      kind: 'lua',
      title: 'Ping',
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
    expect(report.bindings).toBe(49)
    expect(report.modes).toBe(2)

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

  it('handles trex_close_tab safely for managed, dirty, external, and main checkouts', async () => {
    const harness = getHarness()
    const tempBase = realpathSync(mkdtempSync(join(tmpdir(), 'trex-close-e2e-')))
    const repoDir = join(tempBase, 'sample-repo')
    const worktreeRoot = join(tempBase, 'managed-worktrees')
    const externalWorktree = join(tempBase, 'external-wt')

    try {
      expect((await command('git', ['init', '-b', 'main', repoDir])).code).toBe(0)
      writeFileSync(join(repoDir, 'README.md'), '# sample\n', 'utf8')
      expect((await command('git', ['-C', repoDir, 'add', 'README.md'])).code).toBe(0)
      expect(
        (
          await command('git', [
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
        ).code,
      ).toBe(0)

      // 1. Main repository checkout is never treated as a managed worktree
      const mainRes = await harness.doAction<{ action: string; managed: boolean }>(
        'trex_close_tab',
        [`cwd=${repoDir}`, `worktree_root=${worktreeRoot}`, 'close_ui=false'],
      )
      expect(mainRes.value).toEqual({ action: 'tab', managed: false })
      expect(existsSync(repoDir)).toBe(true)

      // 2. External linked worktree outside worktree_root is left untouched
      expect(
        (await command('git', ['-C', repoDir, 'worktree', 'add', '-b', 'ext/one', externalWorktree]))
          .code,
      ).toBe(0)
      const extRes = await harness.doAction<{ action: string; managed: boolean }>(
        'trex_close_tab',
        [`cwd=${externalWorktree}`, `worktree_root=${worktreeRoot}`, 'close_ui=false'],
      )
      expect(extRes.value).toEqual({ action: 'tab', managed: false })
      expect(existsSync(externalWorktree)).toBe(true)

      // 3. Managed worktree under worktree_root: dirty refuses without force, clean removes cleanly
      const created = await harness.doAction<WorktreeResult>('trex_new_worktree', [
        `repo=${repoDir}`,
        'branch=feature/close-me',
        `worktree_root=${worktreeRoot}`,
        'open_tab=false',
      ])
      const wtPath = created.value.path
      expect(existsSync(wtPath)).toBe(true)

      writeFileSync(join(wtPath, 'dirty.txt'), 'uncommitted\n', 'utf8')
      const dirtyRes = await harness.rex([
        'do',
        harness.initLuaPath,
        '--action',
        'trex_close_tab',
        `cwd=${wtPath}`,
        `worktree_root=${worktreeRoot}`,
        'mode=worktree',
        'force=false',
        'close_ui=false',
        '--json',
      ])
      expect(dirtyRes.code).not.toBe(0)
      expect(existsSync(wtPath)).toBe(true)

      const removed = await harness.doAction<{
        action: string
        managed: boolean
        removed_path: string
      }>('trex_close_tab', [
        `cwd=${wtPath}`,
        `worktree_root=${worktreeRoot}`,
        'mode=worktree',
        'force=true',
        'close_ui=false',
      ])
      expect(removed.value).toMatchObject({
        action: 'worktree',
        managed: true,
        removed_path: wtPath,
      })
      expect(existsSync(wtPath)).toBe(false)

      // 4. Recreating the same worktree (reusing kept branch) succeeds cleanly
      const recreated = await harness.doAction<WorktreeResult>('trex_new_worktree', [
        `repo=${repoDir}`,
        'branch=feature/close-me',
        `worktree_root=${worktreeRoot}`,
        'open_tab=false',
      ])
      expect(recreated.value).toMatchObject({
        repo: repoDir,
        branch: 'feature/close-me',
        path: wtPath,
      })
      expect(existsSync(wtPath)).toBe(true)

      // 5. Deleting both worktree and branch, then recreating the same worktree fresh succeeds
      const removedWithBranch = await harness.doAction<{
        action: string
        managed: boolean
        removed_path: string
        deleted_branch: string | null
      }>('trex_close_tab', [
        `cwd=${wtPath}`,
        `worktree_root=${worktreeRoot}`,
        'mode=worktree_and_branch',
        'force=true',
        'close_ui=false',
      ])
      expect(removedWithBranch.value).toMatchObject({
        action: 'worktree_and_branch',
        managed: true,
        removed_path: wtPath,
        deleted_branch: 'feature/close-me',
      })
      expect(existsSync(wtPath)).toBe(false)

      const recreatedFresh = await harness.doAction<WorktreeResult>('trex_new_worktree', [
        `repo=${repoDir}`,
        'branch=feature/close-me',
        `worktree_root=${worktreeRoot}`,
        'open_tab=false',
      ])
      expect(recreatedFresh.value).toMatchObject({
        repo: repoDir,
        branch: 'feature/close-me',
        path: wtPath,
      })
      expect(existsSync(wtPath)).toBe(true)
    } finally {
      rmSync(tempBase, { recursive: true, force: true })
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

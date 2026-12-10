import { existsSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import { trexLuaDir, useRexHarness } from '../common/harness.js'
import { command } from '../common/test-utils.js'

interface WorktreeResult {
  repo: string
  repo_name: string
  branch: string
  path: string
  window_id: string | null
}

interface CloseTabResult {
  action: string
  managed: boolean
  removed_path?: string
  deleted_branch?: string | null
}

async function seedGitRepo(repoDir: string): Promise<void> {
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
}

describe('When loading trex in an isolated REX_CONFIG', () => {
  const getHarness = useRexHarness()

  describe('Given default setup options', () => {
    it('registers all leader/resize bindings, modes, and actions with zero diagnostics', async () => {
      // Arrange
      const harness = getHarness()

      // Act
      const { result, report } = await harness.configCheck()

      // Assert
      expect(result.code, result.stderr).toBe(0)
      expect(report.exists).toBe(true)
      expect(report.path).toBe(harness.initLuaPath)
      expect(report.diagnostics).toEqual([])
      expect(report.bindings).toBe(54)
      expect(report.modes).toBe(2)
      expect(report.actions.map((action) => action.name)).toEqual(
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
      expect(report.actions.find((action) => action.name === 'trex_ping')).toMatchObject({
        name: 'trex_ping',
        kind: 'lua',
        title: 'Ping',
        category: 'trex',
      })
      expect(report.actions.find((action) => action.name === 'trex_ping')?.source).toContain(
        join(trexLuaDir, 'trex/init.lua'),
      )
    })

    it('executes trex_ping via rex do --action and returns pong', async () => {
      // Arrange
      const harness = getHarness()

      // Act
      const { value } = await harness.doAction<string>('trex_ping')

      // Assert
      expect(value).toBe('pong')
    })

    it('invokes a selected action through trex_shortcuts', async () => {
      // Arrange
      const harness = getHarness()

      // Act
      const { value } = await harness.doAction<string>('trex_shortcuts', ['select=trex_ping'])

      // Assert
      expect(value).toBe('pong')
    })
  })

  describe('Given a custom prefix and override_new_tab=false', () => {
    it('omits cmd+t and preserves trex.defaults.prefix', async () => {
      // Arrange
      const harness = getHarness()
      harness.writeInitLua(`require("trex").setup({ prefix = "ctrl+a", override_new_tab = false })\n`)

      // Act
      const { result, report } = await harness.configCheck()
      const { value } = await harness.doEval<{ configured: string; defaultPrefix: string }>(`
        local trex = require("trex")
        local cfg = trex.setup({ prefix = "ctrl+a", override_new_tab = false })
        return {
          configured = cfg.prefix,
          defaultPrefix = trex.defaults.prefix,
        }
      `)

      // Assert
      expect(result.code, result.stderr).toBe(0)
      expect(report.diagnostics).toEqual([])
      expect(report.bindings).toBe(53)
      expect(report.modes).toBe(2)
      expect(value).toEqual({
        configured: 'ctrl+a',
        defaultPrefix: 'ctrl+b',
      })
    })
  })

  describe('Given invalid Lua syntax in init.lua', () => {
    it('exits non-zero and reports diagnostics via rex config check', async () => {
      // Arrange
      const harness = getHarness()
      harness.writeInitLua('local broken = (\n', { injectPackagePath: false })

      // Act
      const { result, report } = await harness.configCheck()

      // Assert
      expect(result.code).not.toBe(0)
      expect(report.diagnostics.length).toBeGreaterThan(0)
    })
  })
})

describe('When managing git worktrees through trex actions', () => {
  const getHarness = useRexHarness()
  let tempBase: string
  let repoDir: string
  let worktreeRoot: string

  beforeEach(async () => {
    tempBase = realpathSync(mkdtempSync(join(tmpdir(), 'trex-wt-e2e-')))
    repoDir = join(tempBase, 'sample-repo')
    worktreeRoot = join(tempBase, 'managed-worktrees')
    await seedGitRepo(repoDir)
  })

  afterEach(() => {
    rmSync(tempBase, { recursive: true, force: true })
  })

  describe('When creating a worktree with trex_new_worktree', () => {
    it('creates a sanitized worktree directory registered in git worktree list', async () => {
      // Arrange
      const harness = getHarness()
      const expectedPath = join(worktreeRoot, 'sample-repo', 'feature-demo')

      // Act
      const { value } = await harness.doAction<WorktreeResult>('trex_new_worktree', [
        `repo=${repoDir}`,
        'branch=feature/demo',
        `worktree_root=${worktreeRoot}`,
        'open_tab=false',
      ])
      const wtList = await command('git', ['-C', repoDir, 'worktree', 'list', '--porcelain'])

      // Assert
      expect(value).toMatchObject({
        repo: repoDir,
        repo_name: 'sample-repo',
        branch: 'feature/demo',
        path: expectedPath,
      })
      expect(existsSync(expectedPath)).toBe(true)
      expect(wtList.code, wtList.stderr).toBe(0)
      expect(wtList.stdout).toContain(`worktree ${expectedPath}`)
      expect(wtList.stdout).toContain('branch refs/heads/feature/demo')
    })

    it('fails cleanly when targeting a non-git directory', async () => {
      // Arrange
      const harness = getHarness()
      const nonGitDir = realpathSync(mkdtempSync(join(tmpdir(), 'trex-nongit-e2e-')))

      try {
        // Act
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

        // Assert
        expect(res.code).not.toBe(0)
        expect(res.stderr + res.stdout).toMatch(/Not a git repository/i)
      } finally {
        rmSync(nonGitDir, { recursive: true, force: true })
      }
    })
  })

  describe('When closing a tab with trex_close_tab', () => {
    describe('Given the main repository checkout', () => {
      it('closes only the tab and leaves the repository untouched', async () => {
        // Arrange
        const harness = getHarness()

        // Act
        const { value } = await harness.doAction<CloseTabResult>('trex_close_tab', [
          `cwd=${repoDir}`,
          `worktree_root=${worktreeRoot}`,
          'close_ui=false',
        ])

        // Assert
        expect(value).toEqual({ action: 'tab', managed: false })
        expect(existsSync(repoDir)).toBe(true)
      })
    })

    describe('Given an external linked worktree outside worktree_root', () => {
      it('closes only the tab and leaves the external worktree untouched', async () => {
        // Arrange
        const harness = getHarness()
        const externalWorktree = join(tempBase, 'external-wt')
        expect(
          (await command('git', ['-C', repoDir, 'worktree', 'add', '-b', 'ext/one', externalWorktree]))
            .code,
        ).toBe(0)

        // Act
        const { value } = await harness.doAction<CloseTabResult>('trex_close_tab', [
          `cwd=${externalWorktree}`,
          `worktree_root=${worktreeRoot}`,
          'close_ui=false',
        ])

        // Assert
        expect(value).toEqual({ action: 'tab', managed: false })
        expect(existsSync(externalWorktree)).toBe(true)
      })
    })

    describe('Given a managed worktree inside worktree_root', () => {
      let wtPath: string

      beforeEach(async () => {
        const harness = getHarness()
        const created = await harness.doAction<WorktreeResult>('trex_new_worktree', [
          `repo=${repoDir}`,
          'branch=feature/close-me',
          `worktree_root=${worktreeRoot}`,
          'open_tab=false',
        ])
        wtPath = created.value.path
      })

      it('refuses to delete a dirty worktree when force is false', async () => {
        // Arrange
        const harness = getHarness()
        writeFileSync(join(wtPath, 'dirty.txt'), 'uncommitted\n', 'utf8')

        // Act
        const res = await harness.rex([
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

        // Assert
        expect(res.code).not.toBe(0)
        expect(existsSync(wtPath)).toBe(true)
      })

      it('removes the worktree while keeping the branch and allows recreating it', async () => {
        // Arrange
        const harness = getHarness()

        // Act
        const removed = await harness.doAction<CloseTabResult>('trex_close_tab', [
          `cwd=${wtPath}`,
          `worktree_root=${worktreeRoot}`,
          'mode=worktree',
          'force=true',
          'close_ui=false',
        ])
        const recreated = await harness.doAction<WorktreeResult>('trex_new_worktree', [
          `repo=${repoDir}`,
          'branch=feature/close-me',
          `worktree_root=${worktreeRoot}`,
          'open_tab=false',
        ])

        // Assert
        expect(removed.value).toMatchObject({
          action: 'worktree',
          managed: true,
          removed_path: wtPath,
        })
        expect(recreated.value).toMatchObject({
          repo: repoDir,
          branch: 'feature/close-me',
          path: wtPath,
        })
        expect(existsSync(wtPath)).toBe(true)
      })

      it('removes both worktree and branch and allows recreating them fresh', async () => {
        // Arrange
        const harness = getHarness()

        // Act
        const removed = await harness.doAction<CloseTabResult>('trex_close_tab', [
          `cwd=${wtPath}`,
          `worktree_root=${worktreeRoot}`,
          'mode=worktree_and_branch',
          'force=true',
          'close_ui=false',
        ])
        const recreated = await harness.doAction<WorktreeResult>('trex_new_worktree', [
          `repo=${repoDir}`,
          'branch=feature/close-me',
          `worktree_root=${worktreeRoot}`,
          'open_tab=false',
        ])

        // Assert
        expect(removed.value).toMatchObject({
          action: 'worktree_and_branch',
          managed: true,
          removed_path: wtPath,
          deleted_branch: 'feature/close-me',
        })
        expect(recreated.value).toMatchObject({
          repo: repoDir,
          branch: 'feature/close-me',
          path: wtPath,
        })
        expect(existsSync(wtPath)).toBe(true)
      })
    })
  })
})

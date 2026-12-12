import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { afterEach, beforeEach } from 'vitest'
import { command, type CommandResult } from './test-utils.js'

const commonDir = dirname(fileURLToPath(import.meta.url))
export const repoRoot = resolve(commonDir, '../..')
export const trexLuaDir = join(repoRoot, 'libs/trex/lua')

export interface RexActionInfo {
  name: string
  kind: string
  title?: string
  category?: string
  source?: string
}

export interface RexDiagnostic {
  severity?: string
  message?: string
  source?: string
  [key: string]: unknown
}

export interface RexConfigCheckReport {
  path: string
  exists: boolean
  bindings: number
  removals: number
  modes: number
  actions: RexActionInfo[]
  diagnostics: RexDiagnostic[]
  [key: string]: unknown
}

export const DEFAULT_INIT_LUA = `require("trex").setup()\n`

/**
 * Isolated Rex CLI harness backed by a temporary REX_CONFIG and XDG directories.
 * Symlinks libs/trex/lua/trex into the isolated rex config directory, matching `mise run install:local`.
 */
export class RexHarness {
  readonly rootDir: string
  readonly xdgConfigHome: string
  readonly xdgCacheHome: string
  readonly rexConfigDir: string
  readonly initLuaPath: string
  readonly env: NodeJS.ProcessEnv

  constructor(initLuaContent = DEFAULT_INIT_LUA) {
    this.rootDir = mkdtempSync(join(tmpdir(), 'trex-e2e-'))
    this.xdgConfigHome = join(this.rootDir, 'config')
    this.xdgCacheHome = join(this.rootDir, 'cache')
    this.rexConfigDir = join(this.xdgConfigHome, 'rex')
    this.initLuaPath = join(this.rexConfigDir, 'init.lua')

    mkdirSync(this.rexConfigDir, { recursive: true })
    mkdirSync(this.xdgCacheHome, { recursive: true })
    symlinkSync(join(trexLuaDir, 'trex'), join(this.rexConfigDir, 'trex'))

    this.env = {
      ...process.env,
      XDG_CONFIG_HOME: this.xdgConfigHome,
      XDG_CACHE_HOME: this.xdgCacheHome,
      REX_CONFIG: this.initLuaPath,
    }

    this.writeInitLua(initLuaContent)
  }

  private withPackagePath(body: string): string {
    const escaped = trexLuaDir.replaceAll('\\', '\\\\').replaceAll('"', '\\"')
    return `package.path = "${escaped}/?.lua;${escaped}/?/init.lua;" .. package.path\n${body}`
  }

  writeInitLua(body: string, options: { injectPackagePath?: boolean } = {}): void {
    const content = options.injectPackagePath === false ? body : this.withPackagePath(body)
    writeFileSync(this.initLuaPath, content, 'utf8')
  }

  async rex(args: string[], timeoutMs = 30_000): Promise<CommandResult> {
    return command('rex', args, {
      cwd: repoRoot,
      env: this.env,
      timeoutMs,
    })
  }

  async configCheck(): Promise<{ result: CommandResult; report: RexConfigCheckReport }> {
    const result = await this.rex(['config', 'check', '--json'])
    const report = JSON.parse(result.stdout) as RexConfigCheckReport
    return { result, report }
  }

  async doAction<T = unknown>(
    action: string,
    extraArgs: string[] = [],
  ): Promise<{ result: CommandResult; value: T }> {
    const result = await this.rex(['do', this.initLuaPath, '--action', action, '--json', ...extraArgs])
    if (result.code !== 0) {
      throw new Error(
        `rex do --action ${action} failed (exit ${result.code}):\nstdout: ${result.stdout}\nstderr: ${result.stderr}`,
      )
    }
    return { result, value: JSON.parse(result.stdout) as T }
  }

  async doEval<T = unknown>(
    luaCode: string,
    extraArgs: string[] = [],
  ): Promise<{ result: CommandResult; value: T }> {
    const script = this.withPackagePath(luaCode)
    const result = await this.rex(['do', '-e', script, '--json', ...extraArgs])
    if (result.code !== 0) {
      throw new Error(
        `rex do -e failed (exit ${result.code}):\nstdout: ${result.stdout}\nstderr: ${result.stderr}`,
      )
    }
    return { result, value: JSON.parse(result.stdout) as T }
  }

  dispose(): void {
    rmSync(this.rootDir, { recursive: true, force: true })
  }
}

export function useRexHarness(initLuaContent = DEFAULT_INIT_LUA): () => RexHarness {
  let harness: RexHarness

  beforeEach(() => {
    harness = new RexHarness(initLuaContent)
  })

  afterEach(() => {
    harness.dispose()
  })

  return () => harness
}

import { spawn } from 'node:child_process'
import { once } from 'node:events'

export interface CommandResult {
  code: number | null
  stdout: string
  stderr: string
}

export interface CommandOptions {
  cwd?: string
  env?: NodeJS.ProcessEnv
  input?: string
  timeoutMs?: number
}

export async function command(
  program: string,
  args: string[],
  options: CommandOptions = {},
): Promise<CommandResult> {
  const child = spawn(program, args, {
    cwd: options.cwd,
    env: options.env,
    stdio: ['pipe', 'pipe', 'pipe'],
  })

  let stdout = ''
  let stderr = ''
  child.stdout.on('data', (chunk) => {
    stdout += chunk
  })
  child.stderr.on('data', (chunk) => {
    stderr += chunk
  })
  child.stdin.end(options.input)

  const timer = setTimeout(() => child.kill('SIGKILL'), options.timeoutMs ?? 30_000)
  try {
    const [code] = await once(child, 'close')
    return { code: code as number | null, stdout, stderr }
  } finally {
    clearTimeout(timer)
  }
}

export async function waitFor<T>(
  label: string,
  probe: () => Promise<T>,
  predicate: (value: T) => boolean = Boolean,
  timeoutMs = 30_000,
  intervalMs = 150,
): Promise<T> {
  const deadline = Date.now() + timeoutMs
  let lastValue: T | undefined
  let lastError: unknown

  while (Date.now() < deadline) {
    try {
      lastValue = await probe()
      lastError = undefined
      if (predicate(lastValue)) {
        return lastValue
      }
    } catch (err) {
      lastError = err
    }
    await new Promise((resolve) => setTimeout(resolve, intervalMs))
  }

  const detail = lastError
    ? `last error: ${String(lastError)}`
    : `last value: ${JSON.stringify(lastValue)}`
  throw new Error(`Timed out waiting for ${label} after ${timeoutMs}ms (${detail})`)
}

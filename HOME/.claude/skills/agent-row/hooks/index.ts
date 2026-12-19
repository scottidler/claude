import type { Register } from 'claude-code'

/**
 * agent-row
 *
 * The default agent panel row is `<agentType>  <live summary>` with no model,
 * so you cannot tell which model a phase-implementer runs on. This hook
 * rewrites each row to `<agentType> [<model>]  <label>`. It replaces the
 * subagentStatusLine setting, which 2.1.323 removed and 2.1.326 kept only as
 * a deprecated key.
 *
 * `label` is the live summary, falling back to `description`. The `claude-`
 * prefix is stripped from the model. A row with no model or no agentType
 * drops that part. The body is cut to `columns` when it is a number.
 */

type RowProps = {
  type?: string
  agentType?: string
  name?: string
  model?: string
  label?: string
  description?: string
  columns?: number
}

export const rowBody = (p: RowProps): string => {
  const model = (p.model ?? '').replace(/^claude-/, '')
  const who = String(p.type ?? p.agentType ?? p.name ?? '')
  const text = String(p.label ?? p.description ?? '').replace(/[\r\n]+/g, ' ')
  const head = [who, model !== '' ? `[${model}]` : ''].filter((x) => x !== '').join(' ')
  const row = head + (head !== '' && text !== '' ? '  ' : '') + text
  return typeof p.columns === 'number' ? row.slice(0, p.columns) : row
}

export const register: Register = (on) => {
  on('ui.render', { component: 'AgentRow' }, async (_$, e, next) => {
    const body = rowBody(e.props as RowProps)
    if (body === '') return next(e)
    return next({ ...e, props: { ...e.props, body } })
  })
}

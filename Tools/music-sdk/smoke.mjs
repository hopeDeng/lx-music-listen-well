import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const toolsDir = path.dirname(fileURLToPath(import.meta.url))
const code = readFileSync(path.join(toolsDir, '../../LxMusic/Resources/music-sdk.js'), 'utf8')

let finishCall
const sandbox = {
  console,
  __lx_msdk_crypto__: () => JSON.stringify({ ok: false, error: 'crypto not used in smoke test' }),
  __lx_msdk_http_cancel__: () => {},
  __lx_msdk_http__: id => {
    const fixture = {
      status: 200,
      headers: {},
      body: JSON.stringify({ status: 'ok', tagvalue: [{ key: '测试热词' }] }),
    }
    queueMicrotask(() => sandbox.__lx_msdk_http_done__(id, JSON.stringify(fixture)))
  },
  __lx_msdk_call_done__: (_, json) => finishCall(json),
}
sandbox.globalThis = sandbox
vm.createContext(sandbox)
vm.runInContext(code, sandbox)

const result = await new Promise((resolve, reject) => {
  finishCall = resolve
  sandbox.__lx_msdk_call__(1, 'kw', 'hotSearch', 'getList', '[]')
  setTimeout(() => reject(new Error('smoke timeout')), 3000)
})

const payload = JSON.parse(result)
if (!payload.ok) throw new Error(`smoke failed: ${JSON.stringify(payload)}`)
if (!payload.result || payload.result.list[0] !== '测试热词') {
  throw new Error(`unexpected result: ${JSON.stringify(payload.result)}`)
}
console.log('smoke ok:', JSON.stringify(payload.result))

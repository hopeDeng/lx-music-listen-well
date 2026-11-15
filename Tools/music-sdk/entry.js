import kw from '../../Vendor/music-sdk/src/utils/musicSdk/kw/index.js'
import kg from '../../Vendor/music-sdk/src/utils/musicSdk/kg/index.js'
import tx from '../../Vendor/music-sdk/src/utils/musicSdk/tx/index.js'
import wy from '../../Vendor/music-sdk/src/utils/musicSdk/wy/index.js'
import mg from '../../Vendor/music-sdk/src/utils/musicSdk/mg/index.js'

const sources = { kw, kg, tx, wy, mg }

globalThis.__lx_msdk_call__ = async function (callID, source, module, method, argsJSON) {
  let payload
  try {
    const target = module === 'root' ? sources[source] : sources[source] && sources[source][module]
    if (!target || typeof target[method] !== 'function') {
      throw new Error(`unsupported method: ${source}.${module}.${method}`)
    }
    const args = argsJSON ? JSON.parse(argsJSON) : []
    const result = await target[method](...args)
    payload = { ok: true, result: result === undefined ? null : result }
  } catch (error) {
    payload = { ok: false, error: String((error && error.message) || error) }
  }

  const json = JSON.stringify(payload)
  if (typeof globalThis.__lx_msdk_call_done__ === 'function') {
    globalThis.__lx_msdk_call_done__(callID, json)
  }
  return json
}

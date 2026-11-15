import { decodeName } from './index'

const callCrypto = (op, payload) => {
  const raw = globalThis.__lx_msdk_crypto__(op, JSON.stringify(payload))
  const result = JSON.parse(raw)
  if (!result.ok) throw new Error(result.error)
  return result.value
}

export const toMD5 = str => callCrypto('md5Hex', { text: String(str) })

export const formatSingerName = (singers, nameKey = 'name', join = '、') => {
  if (Array.isArray(singers)) {
    return decodeName(singers.map(item => item[nameKey]).filter(Boolean).join(join))
  }
  return decodeName(String(singers ?? ''))
}

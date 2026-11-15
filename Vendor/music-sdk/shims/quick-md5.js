const call = payload => {
  const raw = globalThis.__lx_msdk_crypto__('md5Hex', JSON.stringify(payload))
  const result = JSON.parse(raw)
  if (!result.ok) throw new Error(result.error)
  return result.value
}

export const stringMd5 = str => call({ text: String(str) })

export default { stringMd5 }

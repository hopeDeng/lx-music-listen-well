export const AES_MODE = {
  CBC_128_PKCS7Padding: 'AES/CBC/PKCS7Padding',
  ECB_128_NoPadding: 'AES',
  ECB_128_PKCS7Padding: 'AES/ECB/PKCS7Padding',
}

export const RSA_PADDING = {
  OAEPWithSHA1AndMGF1Padding: 'RSA/ECB/OAEPWithSHA1AndMGF1Padding',
  NoPadding: 'RSA/ECB/NoPadding',
}

const call = (op, payload) => {
  const raw = globalThis.__lx_msdk_crypto__(op, JSON.stringify(payload))
  const result = JSON.parse(raw)
  if (!result.ok) throw new Error(result.error)
  return result.value
}

export const aesEncryptSync = (text, key, vi, mode) =>
  call('aesEncrypt', {
    text: String(text),
    key: String(key),
    vi: String(vi ?? ''),
    mode: String(mode),
  })

export const aesDecryptSync = (text, key, vi, mode) =>
  call('aesDecrypt', {
    text: String(text),
    key: String(key),
    vi: String(vi ?? ''),
    mode: String(mode),
  })

export const hashSHA1 = async text => call('sha1Hex', { text: String(text) })

export const rsaEncryptSync = (text, key, padding) =>
  call('rsaEncrypt', {
    text: String(text),
    key: String(key)
      .replace(/-----(BEGIN|END) PUBLIC KEY-----/g, '')
      .replace(/\s+/g, ''),
    padding: String(padding),
  })

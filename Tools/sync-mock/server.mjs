import http from 'node:http'
import crypto from 'node:crypto'
import zlib from 'node:zlib'
import { WebSocketServer } from 'ws'

const PORT = Number(process.env.PORT || 9527)
const AUTH_CODE = '123456'
const CLIENT_ID = 'c1'
const SERVER_NAME = 'Mock'
const SERVER_ID = 'mock1'
const HELLO = 'Hello~::^-^::~v4~'
const ID_PREFIX = 'OjppZDo6'
const AUTH_MSG = 'lx-music auth::'
const MSG_CONNECT = 'lx-music connect'

const md5 = (s) => crypto.createHash('md5').update(s).digest('hex')
const deriveKey = (code) => Buffer.from(md5(code).substring(0, 16)).toString('base64')
const KEY = deriveKey(AUTH_CODE)

const aesEncrypt = (text, key) => {
  const c = crypto.createCipheriv('aes-128-ecb', Buffer.from(key, 'base64'), null)
  return Buffer.concat([c.update(Buffer.from(Buffer.from(text).toString('base64'))), c.final()]).toString('base64')
}
const aesDecrypt = (enc, key) => {
  const d = crypto.createDecipheriv('aes-128-ecb', Buffer.from(key, 'base64'), null)
  const b64 = Buffer.concat([d.update(Buffer.from(enc, 'base64')), d.final()]).toString()
  return Buffer.from(b64, 'base64').toString()
}
const rsaEncrypt = (text, pubBody) => {
  const pem = '-----BEGIN PUBLIC KEY-----\n' + pubBody.replace(/(.{64})/g, '$1\n') + '\n-----END PUBLIC KEY-----'
  return crypto.publicEncrypt({ key: pem, padding: crypto.constants.RSA_PKCS1_OAEP_PADDING, oaepHash: 'sha1' }, Buffer.from(text)).toString('base64')
}

const encodeFrame = (msg) => msg.length > 1024 ? 'cg_' + zlib.gzipSync(Buffer.from(msg)).toString('base64') : msg
const decodeFrame = (frame) => frame.startsWith('cg_') ? zlib.gunzipSync(Buffer.from(frame.slice(3), 'base64')).toString() : frame

const mockSongs = (prefix, n) => Array.from({ length: n }, (_, i) => ({
  id: `${prefix}${i}`,
  name: `Mock Song ${i}`,
  singer: `Mock Singer ${i}`,
  source: 'kw',
  interval: '03:45',
  meta: { songmid: `mid_${prefix}${i}` },
}))
const mockListData = {
  defaultList: [mockSongs('mock_default', 1)[0]],
  loveList: [mockSongs('mock_love', 1)[0]],
  userList: [{ id: 'mock_list', name: 'Mock List', list: mockSongs('mock_song', 20) }],
}

const state = {
  features: null,
  mode: null,
  localMd5: null,
  receivedListMd5: null,
  md5Matched: false,
  listDataSet: false,
  listFinished: false,
  dislikeMd5: null,
  dislikeFinished: false,
  pushedActions: [],
  helloServed: false,
  codeAuthOk: false,
  keyAuthOk: false,
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url, `http://127.0.0.1:${PORT}`)
  const send = (text, code = 200) => { res.writeHead(code, { 'Content-Type': 'text/plain' }); res.end(text) }
  if (url.pathname === '/hello') {
    state.helloServed = true
    return send(HELLO)
  }
  if (url.pathname === '/id') return send(ID_PREFIX + SERVER_ID)
  if (url.pathname === '/state') {
    res.writeHead(200, { 'Content-Type': 'application/json' })
    return res.end(JSON.stringify(state))
  }
  if (url.pathname === '/ah') {
    try {
      if (req.headers.i) {
        const msg = aesDecrypt(req.headers.m, KEY)
        if (req.headers.i !== CLIENT_ID || !msg.startsWith(AUTH_MSG)) return send('Auth failed', 401)
        state.keyAuthOk = true
        return send(aesEncrypt(HELLO, KEY))
      }
      const msg = aesDecrypt(req.headers.m, KEY)
      const [prefix, pubBody, deviceName, platform] = msg.split('\n')
      if (prefix !== AUTH_MSG || platform !== 'lx_music_mobile' || !pubBody) return send('Auth failed', 401)
      const keyInfo = { clientId: CLIENT_ID, key: KEY, serverName: SERVER_NAME }
      state.codeAuthOk = true
      console.log(`[mock] codeAuth ok device=${deviceName}`)
      return send(rsaEncrypt(JSON.stringify(keyInfo), pubBody))
    } catch (err) {
      console.error('[mock] /ah error', err.message)
      return send('Auth failed', 401)
    }
  }
  send('not found', 404)
})

const wss = new WebSocketServer({ server, path: '/socket' })
let counter = 0

wss.on('connection', (ws, req) => {
  const url = new URL(req.url, `http://127.0.0.1:${PORT}`)
  const token = url.searchParams.get('t')
  const clientId = url.searchParams.get('i')
  try {
    if (clientId !== CLIENT_ID || aesDecrypt(token, KEY) !== MSG_CONNECT) {
      ws.close(4100, 'auth failed')
      return
    }
  } catch {
    ws.close(4100, 'auth failed')
    return
  }
  console.log('[mock] socket connected')

  const pending = new Map()
  const sendCall = (path, data, onResponse) => {
    const name = `${path.join('.')}__${++counter}`
    pending.set(name, onResponse)
    ws.send(encodeFrame(JSON.stringify({ name, path, data })))
  }

  const steps = [
    () => sendCall(['getEnabledFeatures'], ['server', { list: 1, dislike: 1 }], (m) => { state.features = m.data; next() }),
    () => sendCall(['finished'], [], () => next()),
    () => sendCall(['list_sync_get_md5'], [], (m) => { state.localMd5 = m.data; next() }),
    () => sendCall(['list_sync_get_sync_mode'], [], (m) => { state.mode = m.data; next() }),
    () => sendCall(['list_sync_get_list_data'], [], (m, raw) => {
      const dataJSON = raw.slice(raw.indexOf('"data":') + 7, raw.length - 1)
      state.receivedListMd5 = md5(dataJSON)
      state.md5Matched = state.localMd5 === state.receivedListMd5
      console.log(`[mock] md5 matched=${state.md5Matched}`)
      next()
    }),
    () => sendCall(['list_sync_set_list_data'], [mockListData], () => { state.listDataSet = true; next() }),
    () => sendCall(['list_sync_finished'], [], () => { state.listFinished = true; next() }),
    () => sendCall(['dislike_sync_get_md5'], [], (m) => { state.dislikeMd5 = m.data; next() }),
    () => sendCall(['dislike_sync_finished'], [], () => { state.dislikeFinished = true; console.log('[mock] sync sequence complete') }),
  ]
  let stepIndex = 0
  const next = () => { if (stepIndex < steps.length) steps[stepIndex++]() }

  const pingTimer = setInterval(() => { if (ws.readyState === 1) ws.send('ping') }, 5000)
  ws.on('message', (raw) => {
    const text = decodeFrame(raw.toString())
    if (text === 'ping') return
    let msg
    try { msg = JSON.parse(text) } catch { ws.close(4100, 'bad json'); return }
    if (msg.path?.length) {
      state.pushedActions.push(msg.path.join('.'))
      ws.send(encodeFrame(JSON.stringify({ name: msg.name, error: null })))
      return
    }
    const onResponse = pending.get(msg.name)
    if (onResponse) {
      pending.delete(msg.name)
      if (msg.error) console.error('[mock] client error', msg.error)
      onResponse(msg, text)
    }
  })
  ws.on('close', () => clearInterval(pingTimer))
  next()
})

server.listen(PORT, '127.0.0.1', () => console.log(`[mock] lx-sync mock server on http://127.0.0.1:${PORT}`))
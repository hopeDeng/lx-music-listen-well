import kw from '../../Vendor/music-sdk/src/utils/musicSdk/kw/index.js'
import kg from '../../Vendor/music-sdk/src/utils/musicSdk/kg/index.js'
import tx from '../../Vendor/music-sdk/src/utils/musicSdk/tx/index.js'
import wy from '../../Vendor/music-sdk/src/utils/musicSdk/wy/index.js'
import mg from '../../Vendor/music-sdk/src/utils/musicSdk/mg/index.js'
import createArtist from './artist.js'
import { httpFetch } from '../../Vendor/music-sdk/src/utils/request'
import { formatPlayTime, decodeName } from '../../Vendor/music-sdk/src/utils/index'
import { formatSinger } from '../../Vendor/music-sdk/src/utils/musicSdk/kw/util'

const KW_BOARD_LIMIT = 100

const kwBoardQualities = formats => {
  const fields = String(formats || '').split('|')
  const has = prefix => fields.some(field => field.startsWith(prefix))
  const types = []
  const _types = {}
  const add = type => {
    types.push({ type, size: null })
    _types[type] = { size: null }
  }
  if (has('MP3128')) add('128k')
  if (has('MP3H')) add('320k')
  if (has('ALFLAC')) add('flac')
  if (has('ZPGA')) add('flac24bit')
  return { types, _types }
}

// The upstream kw board endpoint signs a NoPadding AES payload whose length is
// not block aligned, so it always fails. The legacy ksong endpoint needs no
// encryption and returns the same board content.
kw.leaderboard.getList = async (bangid, page = 1) => {
  const url = `https://kbangserver.kuwo.cn/ksong.s?from=pc&fmt=json&pn=${page - 1}` +
    `&rn=${KW_BOARD_LIMIT}&type=bang&data=content&id=${bangid}` +
    '&show_copyright_off=0&pcmp4=1&isbang=1'
  const { statusCode, body } = await httpFetch(url, { timeout: 20000 }).promise
  if (statusCode !== 200 || !body || !Array.isArray(body.musiclist)) {
    throw new Error('kw board request failed')
  }
  const list = body.musiclist.map(item => {
    const { types, _types } = kwBoardQualities(item.formats)
    const hash = String(item.param || '').split(';')[5] || `MUSIC_${item.id}`
    return {
      singer: formatSinger(decodeName(item.artist)),
      name: decodeName(item.name),
      albumName: decodeName(item.album),
      albumId: item.albumid,
      songmid: item.id,
      hash,
      source: 'kw',
      interval: formatPlayTime(Number(item.song_duration) || 0),
      img: null,
      lrc: null,
      otherSource: null,
      types,
      _types,
      typeUrl: {},
    }
  })
  return {
    total: Number(body.num) || list.length,
    list,
    limit: KW_BOARD_LIMIT,
    page,
    source: 'kw',
  }
}

const sources = { kw, kg, tx, wy, mg }

Object.keys(sources).forEach(key => {
  sources[key].artist = createArtist(key)
})

globalThis.__lx_msdk_call__ = async function (callID, source, module, method, argsJSON) {
  let payload
  try {
    const target = module === 'root' ? sources[source] : sources[source] && sources[source][module]
    if (!target || typeof target[method] !== 'function') {
      throw new Error(`unsupported method: ${source}.${module}.${method}`)
    }
    const args = argsJSON ? JSON.parse(argsJSON) : []
    let result = await target[method](...args)
    if (result && typeof result.then === "function") {
      result = await result
    } else if (result && result.promise && typeof result.promise.then === "function") {
      result = await result.promise
    }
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

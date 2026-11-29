import { httpFetch } from '../../Vendor/music-sdk/src/utils/request'
import { decodeName } from '../../Vendor/music-sdk/src/utils/index'
import { formatSingerName } from '../../Vendor/music-sdk/src/utils/musicSdk/utils'
import { objStr2JSON } from '../../Vendor/music-sdk/src/utils/musicSdk/kw/util'
import { signRequest } from '../../Vendor/music-sdk/src/utils/musicSdk/tx/utils/index'
import { eapiRequest } from '../../Vendor/music-sdk/src/utils/musicSdk/wy/utils/index'
import { createSignature } from '../../Vendor/music-sdk/src/utils/musicSdk/mg/musicSearch'


const asText = value => {
  if (value == null) return null
  const text = decodeName(String(value))
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<[^>]+>/g, '')
    .replace(/&nbsp;/gi, ' ')
    .trim()
  return text || null
}

const asImage = value => {
  let url = asText(value)
  if (!url) return null
  url = url.replace('{size}', '480')
  if (url.startsWith('//')) return `https:${url}`
  if (url.startsWith('http')) return url
  if (url.startsWith('/')) return `http://d.musicapp.migu.cn${url}`
  return url
}

const asString = value => value == null ? '' : String(value)

const asNumber = value => Number(value) || 0

const flatten = rows => (Array.isArray(rows) ? rows : []).reduce(
  (all, row) => all.concat(Array.isArray(row) ? row : [row]),
  []
)

const formatDuration = value => {
  if (typeof value === 'string' && value.includes(':')) return asText(value)
  const seconds = Math.max(0, Math.floor(asNumber(value)))
  if (!seconds) return null
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`
}

const pageResult = (source, list, total, page, limit) => ({
  list,
  total,
  page,
  limit,
  allPage: Math.max(1, Math.ceil(total / Math.max(limit, 1))),
  source,
})

const matchesName = (value, expected) => {
  const target = asText(expected)
  if (!target) return true
  const values = Array.isArray(value) ? value : [value]
  return values.some(item => asText(item && item.name ? item.name : item) === target)
}

const collectPages = async (fetchPage, rowsOf, totalOf) => {
  const all = []
  let page = 1
  while (page <= 20) {
    const result = await fetchPage(page, 100)
    const rows = rowsOf(result)
    if (!rows.length) break
    all.push(...rows)
    const total = asNumber(totalOf(result))
    if (total && all.length >= total) break
    page += 1
  }
  return all
}

const collectedMgSongs = new Map()
const collectedArtistSongs = new Map()

const collectArtistSongs = (source, artist, fetchSongs) => {
  const fallback = artistArgument(artist)
  const key = `${source}:${fallback.id || ''}:${fallback.name || ''}`
  if (collectedArtistSongs.has(key)) return collectedArtistSongs.get(key)
  const pending = collectPages(
    (page, limit) => fetchSongs(artist, page, limit),
    result => result.list,
    result => result.total
  ).catch(error => {
    collectedArtistSongs.delete(key)
    throw error
  })
  collectedArtistSongs.set(key, pending)
  return pending
}

const collectMgSongs = async artist => {
  const fallback = artistArgument(artist)
  const key = `${fallback.source || 'mg'}:${fallback.id || ''}:${fallback.name || ''}`
  if (collectedMgSongs.has(key)) return collectedMgSongs.get(key)
  const pending = collectPages(
    (page, limit) => mgRequest(fallback.name || fallback.id, page, limit, 'song'),
    body => flatten(body.songResultData && body.songResultData.result),
    body => body.songResultData && body.songResultData.totalCount
  )
  collectedMgSongs.set(key, pending)
  try {
    return await pending
  } catch (error) {
    collectedMgSongs.delete(key)
    throw error
  }
}

const mgSongItems = (rows, fallback) => rows
  .filter(item => matchesName(item.singerList, fallback.name))
  .map(item => songItem('mg', {
    ...item,
    singer: item.singerList,
    albumName: item.album,
    albumId: item.albumId,
    songmid: item.songId,
    interval: item.duration,
    img: item.img1 || item.img2 || item.img3,
  }))

const albumSongsFromArtist = async (source, fetchSongs, artist, album, page, limit) => {
  const songs = await collectArtistSongs(source, artist, fetchSongs)
  const albumId = asString(album && (album.id ?? album.albumId ?? album.albumid))
  const albumName = asText(album && (album.name ?? album.albumName))
  const matched = songs.filter(song => {
    const songAlbumId = asString(song.albumId ?? song.albumid ?? song.album_mid ?? song.albummid)
    if (albumId && songAlbumId) return songAlbumId === albumId
    return matchesName(song.albumName, albumName)
  })
  const start = Math.max(0, (page - 1) * limit)
  return pageResult(source, matched.slice(start, start + limit), matched.length, page, limit)
}

const infoList = rows => (rows || [])
  .map(row => ({ label: asText(row.label), value: asText(row.value) }))
  .filter(row => row.label && row.value)

const artistItem = (source, id, name, pic, extra = {}) => {
  const infos = Object.keys(extra).map(label => ({ label, value: extra[label] }))
  return {
    id: asString(id ?? name),
    name: asText(name) || '',
    img: asImage(pic),
    desc: asText(extra['简介']),
    source,
    infos: infoList(infos),
  }
}

const detailItem = (source, item, fallback = {}) => ({
  id: asString(item.id ?? fallback.id ?? item.name ?? fallback.name),
  name: asText(item.name ?? fallback.name) || '',
  img: asImage(item.img ?? fallback.img),
  desc: asText(item.desc),
  source,
  infos: infoList(item.infos),
})

const songItem = (source, raw) => {
  const singerValue = raw.singer ?? raw.author_name ?? raw.artist ?? raw.SINGER
  const interval = raw.interval ?? raw.duration ?? raw.DURATION
  return {
    name: asText(raw.name ?? raw.songname ?? raw.SONGNAME ?? raw.title) || '',
    singer: Array.isArray(singerValue) ? formatSingerName(singerValue) : asText(singerValue) || '',
    source,
    interval: formatDuration(interval),
    albumName: asText(raw.albumName ?? raw.album_name ?? raw.album ?? raw.ALBUM),
    albumId: asString(raw.albumId ?? raw.albumid ?? raw.album_mid ?? raw.albummid),
    songmid: asString(raw.songmid ?? raw.musicrid ?? raw.songId ?? raw.id ?? raw.hash),
    hash: raw.hash ? asString(raw.hash) : null,
    copyrightId: raw.copyrightId ? asString(raw.copyrightId) : null,
    img: asImage(raw.img ?? raw.picUrl ?? raw.cover ?? raw.hts_img ?? raw.web_albumpic_short),
    lrc: null,
    lrcUrl: asText(raw.lrcUrl),
    mrcUrl: asText(raw.mrcUrl ?? raw.mrcurl),
    trcUrl: asText(raw.trcUrl),
    types: raw.types || [],
    _types: raw._types || {},
    typeUrl: {},
  }
}

const albumItem = (source, raw) => {
  const authorValue = raw.author ?? raw.singer ?? raw.singername ?? raw.artist
  return {
    id: asString(raw.id ?? raw.albumid ?? raw.albumId ?? raw.albummid ?? raw.albumMid),
    name: asText(raw.name ?? raw.albumname ?? raw.albumName ?? raw.title) || '',
    author: Array.isArray(authorValue) ? formatSingerName(authorValue) : asText(authorValue),
    img: asImage(raw.img ?? raw.picUrl ?? raw.cover ?? raw.hts_img ?? raw.imgurl ?? raw.img1),
    total: raw.total ?? raw.musiccnt ?? raw.songCount ?? raw.size ?? null,
    playCount: asText(raw.playCount ?? raw.playcnt ?? raw.PLAYCNT),
    source,
  }
}

const artistArgument = value => typeof value === 'string'
  ? { id: value, name: value }
  : value || {}

const queryString = params => Object.keys(params)
  .map(key => `${key}=${encodeURIComponent(params[key])}`)
  .join('&')

const parseKuwoBody = body => {
  if (!body) return null
  if (typeof body === 'object') return body
  const text = String(body).trim()
  try {
    return JSON.parse(text)
  } catch (error) {}
  try {
    return JSON.parse(text.replace(/'/g, '"'))
  } catch (error) {}
  try {
    return objStr2JSON(text)
  } catch (error) {}
  return null
}

const kwRequest = async params => {
  const { body } = await httpFetch(
    `https://search.kuwo.cn/r.s?${queryString(params)}`,
    { timeout: 20000 }
  ).promise
  return parseKuwoBody(body)
}

const kw = {
  async search(keyword, page = 1, limit = 20) {
    const data = await kwRequest({
      pn: page - 1,
      rn: limit,
      all: keyword,
      ft: 'artist',
      newsearch: 1,
      itemset: 'artist_2015',
      client: 'kt',
      cluster: 0,
      rformat: 'json',
      encoding: 'utf8',
      hts_pic: 1,
    })
    if (!data) throw new Error('kw artist search failed')
    const list = (data.abslist || []).map(item => artistItem('kw', item.ARTISTID, item.ARTIST,
      item.ARTISTPIC || `${item.BASEPICPATH || ''}${item.PIC || ''}`, {
        '简介': item.DESC,
        '地区': item.COUNTRY,
        '歌曲数': item.SONGNUM,
        '专辑数': item.ALBUMNUM,
      }))
    return pageResult('kw', list, asNumber(data.TOTAL), page, limit)
  },
  async detail(artist) {
    const fallback = artistArgument(artist)
    const data = await kwRequest({
      stype: 'artistinfo',
      artistid: fallback.id,
      encoding: 'utf8',
      pcjson: 1,
    })
    if (!data || !data.name) throw new Error('kw artist detail failed')
    return detailItem('kw', {
      id: data.id ?? fallback.id,
      name: data.name,
      img: data.hts_pic || (data.pic ? `https://img1.kuwo.cn/star/starheads/${data.pic}` : fallback.img),
      desc: data.info || data.desc,
      infos: [
        { label: '地区', value: data.country },
        { label: '生日', value: data.birthday },
        { label: '歌曲数', value: data.musicnum },
        { label: '专辑数', value: data.albumnum },
        { label: '语言', value: data.language },
      ],
    }, fallback)
  },
  async songs(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const data = await kwRequest({
      pn: page - 1,
      rn: limit,
      artistid: fallback.id,
      stype: 'artist2music',
      sortby: 0,
      encoding: 'utf8',
      plat: 'pc',
      pcjson: 1,
    })
    if (!data) throw new Error('kw artist songs failed')
    const list = (data.musiclist || []).map(item => songItem('kw', item))
    return pageResult('kw', list, asNumber(data.total || list.length), page, limit)
  },
  async albums(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const data = await kwRequest({
      pn: page - 1,
      rn: limit,
      artistid: fallback.id,
      stype: 'albumlist',
      sortby: 1,
      encoding: 'utf8',
      plat: 'pc',
      pcjson: 1,
    })
    if (!data) throw new Error('kw artist albums failed')
    const list = (data.albumlist || []).map(item => albumItem('kw', item))
    return pageResult('kw', list, asNumber(data.total || list.length), page, limit)
  },
  async albumSongs(artist, album, page = 1, limit = 20) {
    return albumSongsFromArtist('kw', (value, p) => kw.songs(value, p, 1000), artist, album, page, limit)
  },
}

const kgRequest = async path => {
  const { statusCode, body } = await httpFetch(
    `https://mobiles.kugou.com${path}`,
    { timeout: 20000 }
  ).promise
  if (statusCode !== 200 || !body) throw new Error('kg artist request failed')
  if (body.status !== undefined && body.status !== 1) {
    throw new Error(body.error || 'kg artist request failed')
  }
  return body
}

const kg = {
  async search(keyword, page = 1, limit = 20) {
    const body = await kgRequest(`/api/v3/search/singer?${queryString({
      keyword,
      page,
      pagesize: limit,
    })}`)
    if (body.status !== 1) throw new Error(body.error || 'kg artist search failed')
    const list = (body.data || []).map(item => artistItem('kg', item.singerid, item.singername,
      item.imgurl || item.pic, {
        '歌曲数': item.songcount,
      }))
    const total = body.total ?? (body.data && body.data.total) ?? list.length
    return pageResult('kg', list, asNumber(total), page, limit)
  },
  async detail(artist) {
    const fallback = artistArgument(artist)
    if (!fallback.id) throw new Error('kg artist not found')
    const body = await kgRequest(`/api/v5/singer/info?${queryString({ singerid: fallback.id })}`)
    const info = body.data || {}
    return detailItem('kg', {
      id: fallback.id,
      name: info.singername || fallback.name,
      img: info.imgurl || fallback.img,
      desc: info.intro || info.profile,
      infos: [
        { label: '歌曲数', value: info.songcount },
        { label: '简介', value: info.intro || info.profile },
      ],
    }, fallback)
  },
  async songs(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const body = await kgRequest(`/api/v5/singer/song?${queryString({
      singerid: fallback.id,
      page,
      pagesize: limit,
    })}`)
    const data = body.data || {}
    const list = (data.info || []).map(item => songItem('kg', item))
    return pageResult('kg', list, asNumber(data.total || list.length), page, limit)
  },
  async albums(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const body = await kgRequest(`/api/v5/singer/album?${queryString({
      singerid: fallback.id,
      page,
      pagesize: limit,
    })}`)
    const data = body.data || {}
    const list = (data.info || []).map(item => albumItem('kg', item))
    return pageResult('kg', list, asNumber(data.total || list.length), page, limit)
  },
  async albumSongs(artist, album, page = 1, limit = 20) {
    return albumSongsFromArtist('kg', (value, p) => kg.songs(value, p, 1000), artist, album, page, limit)
  },
}

const txRequest = async (module, method, param) => {
  const payload = {
    comm: { ct: 19, cv: 1859, uin: 0, tmeAppID: 'qqmusic', tmeLoginType: 0 },
    [module]: { module, method, param },
  }
  const { body } = await signRequest(payload)
  const req = (body && body[module]) || (body && body.req)
  if (!req || (req.code !== undefined && req.code !== 0)) throw new Error(`${module} failed`)
  return (req.data && req.data.body) || req.data || {}
}

const txArtistImage = mid => `https://y.gtimg.cn/music/photo_new/T001R800x800M000${mid}.jpg`

const tx = {
  async search(keyword, page = 1, limit = 20) {
    const data = await txRequest('music.search.SearchCgiService', 'DoSearchForQQMusicDesktop', {
      grp: 1,
      num_per_page: limit,
      page_num: page,
      query: keyword,
      search_type: 1,
    })
    const singer = data.singer || {}
    const list = (singer.list || []).map(item => {
      const mid = item.singer_mid || item.mid || item.id
      return artistItem('tx', mid, item.name, item.cover || txArtistImage(mid), {
        '简介': item.desc,
      })
    })
    return pageResult('tx', list, asNumber(data.meta && data.meta.sum || singer.total || list.length), page, limit)
  },
  async detail(artist) {
    const fallback = artistArgument(artist)
    const data = await txRequest('music.artist.ArtistDetailService', 'GetArtistDetail', {
      singer_mid: fallback.id,
      mid: fallback.id,
    })
    return detailItem('tx', {
      id: data.id || fallback.id,
      name: data.name || data.singer_name || data.singerName,
      img: data.cover || data.img || data.picUrl,
      desc: data.desc || data.briefDesc,
      infos: [
        { label: '粉丝数', value: data.fans || data.fanCount },
        { label: '简介', value: data.desc || data.briefDesc },
      ],
    }, fallback)
  },
  async songs(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const data = await txRequest('music.artist.ArtistSongService', 'GetArtistSong', {
      singer_mid: fallback.id,
      mid: fallback.id,
      begin: (page - 1) * limit,
      num: limit,
    })
    const list = (data.songlist || data.list || data.songs || []).map(item => songItem('tx', item))
    return pageResult('tx', list, asNumber(data.total || list.length), page, limit)
  },
  async albums(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const data = await txRequest('music.artist.ArtistAlbumService', 'GetArtistAlbum', {
      singer_mid: fallback.id,
      mid: fallback.id,
      begin: (page - 1) * limit,
      num: limit,
    })
    const list = (data.albumlist || data.list || data.albums || []).map(item => albumItem('tx', item))
    return pageResult('tx', list, asNumber(data.total || list.length), page, limit)
  },
  async albumSongs(artist, album, page = 1, limit = 20) {
    return albumSongsFromArtist('tx', (value, p) => tx.songs(value, p, 1000), artist, album, page, limit)
  },
}

const wyRequest = async (url, data) => {
  const { body } = await eapiRequest(url, data).promise
  const payload = body || {}
  if (payload.code !== undefined && ![0, 200].includes(asNumber(payload.code))) {
    throw new Error(payload.message || payload.error || 'wy artist request failed')
  }
  return payload
}

const wyArtistImage = item => item.picUrl || item.img1v1Url || item.avatarUrl || item.cover

const wy = {
  async search(keyword, page = 1, limit = 20) {
    const body = await wyRequest('/api/cloudsearch/pc', {
      s: keyword,
      type: 100,
      limit,
      total: page === 1,
      offset: limit * (page - 1),
    })
    const result = body.result || {}
    const list = (result.artists || []).map(item => artistItem('wy', item.id, item.name,
      wyArtistImage(item), {
        '简介': item.briefDesc,
        '歌曲数': item.musicSize || item.songCount,
        '专辑数': item.albumSize || item.albumCount,
      }))
    return pageResult('wy', list, asNumber(result.artistCount || list.length), page, limit)
  },
  async detail(artist) {
    const fallback = artistArgument(artist)
    const body = await wyRequest('/api/artist/head/info/get', { id: fallback.id })
    const info = body.artist || body
    return detailItem('wy', {
      id: info.id || fallback.id,
      name: info.name,
      img: wyArtistImage(info) || fallback.img,
      desc: info.briefDesc || info.desc,
      infos: [
        { label: '简介', value: info.briefDesc || info.desc },
        { label: '歌曲数', value: info.musicSize || info.songCount },
        { label: '专辑数', value: info.albumSize || info.albumCount },
      ],
    }, fallback)
  },
  async songs(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const body = await wyRequest('/api/artist/songs', {
      id: fallback.id,
      offset: limit * (page - 1),
      limit,
      order: 'hot',
    })
    const list = (body.songs || body.hotSongs || []).map(item => songItem('wy', {
      ...item,
      singer: item.ar,
      albumName: item.al && item.al.name,
      albumId: item.al && item.al.id,
      img: item.al && item.al.picUrl,
      interval: Math.round(asNumber(item.dt) / 1000),
    }))
    return pageResult('wy', list, asNumber(body.total || list.length), page, limit)
  },
  async albums(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const body = await wyRequest('/api/artist/album', {
      id: fallback.id,
      offset: limit * (page - 1),
      limit,
    })
    const list = (body.hotAlbums || body.albums || []).map(item => albumItem('wy', {
      id: item.id,
      name: item.name,
      author: item.artist,
      img: item.picUrl,
      total: item.size,
    }))
    return pageResult('wy', list, asNumber(body.total || list.length), page, limit)
  },
  async albumSongs(artist, album, page = 1, limit = 20) {
    return albumSongsFromArtist('wy', (value, p) => wy.songs(value, p, 1000), artist, album, page, limit)
  },
}

const mgRequest = async (text, page, limit, type) => {
  const time = String(Date.now())
  const signed = createSignature(time, text)
  const switchValue = {
    song: type === 'song' ? 1 : 0,
    album: type === 'album' ? 1 : 0,
    singer: type === 'singer' ? 1 : 0,
    tagSong: 0,
    mvSong: 0,
    bestShow: 0,
    songlist: 0,
    lyricSong: 0,
  }
  const url = `https://jadeite.migu.cn/music_search/v3/search/searchAll?${queryString({
    isCorrect: 0,
    isCopyright: 1,
    searchSwitch: JSON.stringify(switchValue),
    pageSize: limit,
    text,
    pageNo: page,
    sort: 0,
    sid: 'USS',
  })}`
  const { body } = await httpFetch(url, {
    headers: {
      uiVersion: 'A_music_3.6.1',
      deviceId: signed.deviceId,
      timestamp: time,
      sign: signed.sign,
      channel: '0146921',
      'User-Agent': 'Mozilla/5.0 (Linux; U; Android 11.0.0; zh-cn; MI 11 Build/OPR1.170623.032) AppleWebKit/534.30 (KHTML, like Gecko) Version/4.0 Mobile Safari/534.30',
    },
    timeout: 20000,
  }).promise
  if (!body || body.code !== '000000') throw new Error(body && body.info || 'mg artist request failed')
  return body
}

const mgArtistImage = item => {
  const images = item.singerPicUrl || []
  return (images[0] && images[0].img) || item.img || item.picUrl
}

const mg = {
  async search(keyword, page = 1, limit = 20) {
    const body = await mgRequest(keyword, page, limit, 'singer')
    const data = body.singerResultData || {}
    const list = flatten(data.result).map(item => artistItem('mg', item.id, item.name,
      mgArtistImage(item), {
        '歌曲数': item.songCount,
        '专辑数': item.albumCount,
      }))
    return pageResult('mg', list, asNumber(data.totalCount || list.length), page, limit)
  },
  async detail(artist) {
    const fallback = artistArgument(artist)
    const rows = await collectPages(
      (page, limit) => mgRequest(fallback.name || fallback.id, page, limit, 'singer'),
      body => flatten(body.singerResultData && body.singerResultData.result),
      body => body.singerResultData && body.singerResultData.totalCount
    )
    const found = rows.find(item => asString(item.id) === asString(fallback.id))
    if (!found) throw new Error('mg artist detail failed')
    return detailItem('mg', {
      id: found.id || fallback.id,
      name: found.name || fallback.name,
      img: mgArtistImage(found) || fallback.img,
      desc: asText(`歌曲 ${found.songCount || 0} 首，专辑 ${found.albumCount || 0} 张`),
      infos: [
        { label: '歌曲数', value: found.songCount },
        { label: '专辑数', value: found.albumCount },
      ],
    }, fallback)
  },
  async songs(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const rows = await collectPages(
      (p, l) => mgRequest(fallback.name || fallback.id, p, l, 'song'),
      body => flatten(body.songResultData && body.songResultData.result),
      body => body.songResultData && body.songResultData.totalCount
    )
    const list = mgSongItems(rows, fallback)
    const start = Math.max(0, (page - 1) * limit)
    return pageResult('mg', list.slice(start, start + limit), list.length, page, limit)
  },
  async albums(artist, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const rows = await collectPages(
      (p, l) => mgRequest(fallback.name || fallback.id, p, l, 'album'),
      body => flatten(body.albumResultData && body.albumResultData.result),
      body => body.albumResultData && body.albumResultData.totalCount
    )
    const list = rows
      .filter(item => matchesName(
        item.singer ?? item.author ?? item.singerName ?? item.artist,
        fallback.name
      ))
      .map(item => albumItem('mg', item))
    const start = Math.max(0, (page - 1) * limit)
    return pageResult('mg', list.slice(start, start + limit), list.length, page, limit)
  },
  async albumSongs(artist, album, page = 1, limit = 20) {
    const fallback = artistArgument(artist)
    const rows = await collectMgSongs(fallback)
    const list = mgSongItems(rows, fallback)
    const albumId = asString(album && (album.id ?? album.albumId ?? album.albumid))
    const albumName = asText(album && (album.name ?? album.albumName))
    const matched = list.filter(song => {
      const songAlbumId = asString(song.albumId ?? song.albumid ?? song.album_mid ?? song.albummid)
      if (albumId && songAlbumId) return songAlbumId === albumId
      return matchesName(song.albumName, albumName)
    })
    const start = Math.max(0, (page - 1) * limit)
    return pageResult('mg', matched.slice(start, start + limit), matched.length, page, limit)
  },
}

const artists = { kw, kg, tx, wy, mg }

export default source => artists[source]

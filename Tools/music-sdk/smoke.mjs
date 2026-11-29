import assert from 'node:assert/strict'
import { createCipheriv, createHash } from 'node:crypto'
import { existsSync, readFileSync } from 'node:fs'
import vm from 'node:vm'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const toolsDir = path.dirname(fileURLToPath(import.meta.url))
assert(existsSync(path.join(toolsDir, 'artist.js')), 'artist module must live outside Vendor/music-sdk so sync.sh preserves it')
const code = readFileSync(path.join(toolsDir, '../../LxMusic/Resources/music-sdk.js'), 'utf8')

const hotFixture = { status: 'ok', tagvalue: [{ key: '测试热词' }] }
const unsafeFixture = "globalThis.__unsafe_eval__ = true; ({})"
const cover = 'http://image.test/artist.jpg'
const songCover = 'http://image.test/song.jpg'
const albumCover = 'http://image.test/album.jpg'

const kwSearch = {
  SHOW: '1',
  TOTAL: '1',
  abslist: [{ ARTISTID: '336', ARTIST: '周杰伦', ARTISTPIC: cover, DESC: '华语流行男歌手', SONGNUM: '1706' }],
}
const kwDetail = {
  id: '336',
  name: '周杰伦',
  desc: '华语流行男歌手',
  pic: '120/s4s3/336.jpg',
  hts_pic: cover,
  country: '中国台湾',
  birthday: '1979-01-18',
  musicnum: '1706',
}
const kwSongs = {
  total: '1',
  musiclist: [{
    musicrid: 'kw-song-1',
    name: '晴天',
    artist: '周杰伦',
    album: '叶惠美',
    albumid: 'kw-album-1',
    duration: '269',
    img: songCover,
  }],
}
const kwSongsPaged = {
  1: {
    total: '2',
    musiclist: [{
      musicrid: 'kw-song-1',
      name: '晴天',
      artist: '周杰伦',
      album: '叶惠美',
      albumid: 'kw-album-1',
      duration: '269',
      img: songCover,
    }],
  },
  2: {
    total: '2',
    musiclist: [{
      musicrid: 'kw-song-2',
      name: '稻香',
      artist: '周杰伦',
      album: '叶惠美',
      albumid: 'kw-album-1',
      duration: '269',
      img: songCover,
    }],
  },
  3: { total: '2', musiclist: [] },
}
const kwAlbums = {
  total: '1',
  albumlist: [{
    albumid: 'kw-album-1',
    id: 'kw-album-1',
    name: '叶惠美',
    artist: '周杰伦',
    img: albumCover,
    musiccnt: '10',
    pub: '2003-07-31',
  }],
}

const kgSearch = { status: 1, total: 40, data: [{ singerid: 3520, singername: '周杰伦', imgurl: cover }] }
const kgDetail = {
  data: { singername: '周杰伦', intro: '华语流行男歌手', imgurl: 'http://image.test/{size}/artist.jpg', songcount: 358 },
}
const kgSongs = {
  data: {
    total: 1,
    info: [{
      songname: '晴天',
      author_name: '周杰伦',
      album_name: '叶惠美',
      hash: 'kg-song-1',
      duration: 269,
      img: songCover,
    }],
  },
}
const kgAlbums = {
  data: {
    total: 1,
    info: [{ albumid: 7001, albumname: '叶惠美', singername: '周杰伦', imgurl: 'http://image.test/{size}/album.jpg', songcount: 10 }],
  },
}

const txSearch = {
  code: 0,
  req: {
    code: 0,
    data: {
      body: { singer: { list: [{ singer_mid: 'tx-artist-1', name: '周杰伦', desc: '华语流行男歌手' }] } },
      meta: { sum: 1 },
    },
  },
}
const txDetail = {
  code: 0,
  'music.artist.ArtistDetailService': {
    code: 0,
    data: { body: { name: '周杰伦', desc: '华语流行男歌手', cover } },
  },
}
const txSongs = {
  code: 0,
  'music.artist.ArtistSongService': {
    code: 0,
    data: {
      body: {
        total: 1,
        songlist: [{
          songmid: 'tx-song-1',
          name: '晴天',
          singer: [{ name: '周杰伦' }],
          albumName: '叶惠美',
          albumname: '叶惠美',
          albummid: 'tx-album-1',
          interval: 269,
          cover: songCover,
        }],
      },
    },
  },
}
const txAlbums = {
  code: 0,
  'music.artist.ArtistAlbumService': {
    code: 0,
    data: {
      body: {
        total: 1,
        albumlist: [{
          albummid: 'tx-album-1',
          albumname: '叶惠美',
          singer: [{ name: '周杰伦' }],
          cover: albumCover,
        }],
      },
    },
  },
}

const wySearch = {
  code: 200,
  result: { artists: [{ id: 1, name: '周杰伦', picUrl: cover, briefDesc: '华语流行男歌手' }], artistCount: 1 },
}
const wyDetail = {
  code: 200,
  artist: { id: 1, name: '周杰伦', picUrl: cover, briefDesc: '华语流行男歌手' },
}
const wySongs = {
  code: 200,
  songs: [{
    id: 1,
    name: '晴天',
    ar: [{ name: '周杰伦' }],
    al: { id: 2, name: '叶惠美', picUrl: songCover },
    dt: 269000,
  }],
}
const wyAlbums = {
  code: 200,
  hotAlbums: [{ id: 2, name: '叶惠美', picUrl: albumCover, artist: { name: '周杰伦' }, size: 10 }],
}

const mgSearch = {
  code: '000000',
  singerResultData: {
    totalCount: '2',
    result: [{
      id: '113',
      name: '周杰伦',
      singerPicUrl: [{ img: cover }],
      songCount: '9',
      albumCount: '1',
    }, {
      id: '112',
      name: '周杰伦',
      singerPicUrl: [{ img: cover }],
      songCount: '407',
      albumCount: '41',
    }],
  },
}
const mgSongs = {
  code: '000000',
  songResultData: {
    totalCount: '2',
    result: [[{
      songId: 'mg-song-2',
      copyrightId: 'mg-copyright-2',
      name: '编花篮',
      singerList: [{ name: '林俊杰' }],
      album: '第二天堂',
      albumId: 'mg-album-2',
      duration: 200,
      img1: songCover,
    }, {
      songId: 'mg-song-1',
      copyrightId: 'mg-copyright-1',
      name: '晴天',
      singerList: [{ name: '周杰伦' }],
      album: '叶惠美',
      albumId: 'mg-album-1',
      duration: 269,
      img1: songCover,
    }]],
  },
}
const mgAlbums = {
  code: '000000',
  albumResultData: {
    totalCount: '2',
    result: [[{
      albumId: 'mg-album-2',
      name: '第二天堂',
      singer: '林俊杰',
      img1: albumCover,
      songCount: 10,
    }, {
      albumId: 'mg-album-1',
      name: '叶惠美',
      singer: '周杰伦',
      img1: albumCover,
      songCount: 10,
    }]],
  },
}

const mgSingerPageOne = {
  code: '000000',
  singerResultData: {
    totalCount: '2',
    result: [{
      id: '113',
      name: '周杰伦',
      singerPicUrl: [{ img: cover }],
      songCount: '9',
      albumCount: '1',
    }],
  },
}
const mgSingerPageTwo = {
  code: '000000',
  singerResultData: {
    totalCount: '2',
    result: [{
      id: '112',
      name: '周杰伦',
      singerPicUrl: [{ img: cover }],
      songCount: '407',
      albumCount: '41',
    }],
  },
}
const mgSingerPageEmpty = {
  code: '000000',
  singerResultData: { totalCount: '2', result: [] },
}
const mgSongsPaged = {
  1: {
    code: '000000',
    songResultData: {
      totalCount: '2',
      result: [[{
        songId: 'mg-song-2',
        name: '编花篮',
        singerList: [{ name: '林俊杰' }],
        album: '第二天堂',
        albumId: 'mg-album-2',
        duration: 200,
        img1: songCover,
      }]],
    },
  },
  2: {
    code: '000000',
    songResultData: {
      totalCount: '2',
      result: [[{
        songId: 'mg-song-1',
        name: '晴天',
        singerList: [{ name: '周杰伦' }],
        album: '叶惠美',
        albumId: 'mg-album-1',
        duration: 269,
        img1: songCover,
      }]],
    },
  },
  3: { code: '000000', songResultData: { totalCount: '2', result: [] } },
}
const mgAlbumsPaged = {
  1: {
    code: '000000',
    albumResultData: {
      totalCount: '2',
      result: [[{
        albumId: 'mg-album-2',
        name: '第二天堂',
        singer: '林俊杰',
        img1: albumCover,
        songCount: 10,
      }]],
    },
  },
  2: {
    code: '000000',
    albumResultData: {
      totalCount: '2',
      result: [[{
        albumId: 'mg-album-1',
        name: '叶惠美',
        singer: '周杰伦',
        img1: albumCover,
        songCount: 10,
      }]],
    },
  },
  3: { code: '000000', albumResultData: { totalCount: '2', result: [] } },
}

const aesEncrypt = (payload) => {
  const key = Buffer.from(payload.key, 'base64')
  const iv = Buffer.from(payload.vi || '', 'base64')
  const mode = payload.mode.includes('ECB') ? 'aes-128-ecb' : 'aes-128-cbc'
  const cipher = createCipheriv(mode, key, iv)
  return Buffer.concat([cipher.update(Buffer.from(payload.text, 'base64')), cipher.final()]).toString('base64')
}

let wyCallIndex = 0
let kwPagedSongs = false
let kwSongRequests = 0
let kgBusinessError = false
let wyBusinessError = false
let mgDetailPaged = false
let mgFilteredPaged = false
let mgSongRequests = 0

const paramOf = (url, name) => new URL(url).searchParams.get(name) || ''
const pageFixture = (pages, page) => pages[page] || pages[Math.max(...Object.keys(pages).map(Number))]

const fixtureFor = (raw) => {
  const request = JSON.parse(raw)
  const url = request.url
  let body = hotFixture
  if (url.includes('search.kuwo.cn')) {
    if (decodeURIComponent(url).includes('all=__unsafe__')) body = unsafeFixture
    else if (url.includes('stype=artistinfo')) body = kwDetail
    else if (url.includes('stype=artist2music')) {
      kwSongRequests += 1
      body = kwPagedSongs ? pageFixture(kwSongsPaged, Number(paramOf(url, 'pn')) + 1) : kwSongs
    }
    else if (url.includes('stype=albumlist')) body = kwAlbums
    else body = kwSearch
  } else if (url.includes('kugou.com/api/v3/search/singer')) {
    body = kgSearch
  } else if (url.includes('kugou.com/api/v5/singer/info')) {
    body = kgDetail
  } else if (url.includes('kugou.com/api/v5/singer/song')) {
    body = kgBusinessError ? { status: 0, error: 'kg business error' } : kgSongs
  } else if (url.includes('kugou.com/api/v5/singer/album')) {
    body = kgAlbums
  } else if (url.includes('u.y.qq.com')) {
    const requestBody = JSON.parse(request.body || '{}')
    const key = Object.keys(requestBody).find(item => item.startsWith('music.artist.')) || 'music.search.SearchCgiService'
    body = key.includes('Search') ? txSearch
      : key.includes('Detail') ? txDetail
        : key.includes('Song') ? txSongs
          : txAlbums
  } else if (url.includes('interface.music.163.com/eapi/batch')) {
    if (wyBusinessError) {
      body = { code: 400, message: 'wy business error' }
    } else {
      const fixtures = [wySearch, wyDetail, wySongs, wyAlbums]
      body = fixtures[Math.min(wyCallIndex++, fixtures.length - 1)]
    }
  } else if (url.includes('jadeite.migu.cn')) {
    const decoded = decodeURIComponent(url)
    if (decoded.includes('%22song%22%3A1') || decoded.includes('"song":1')) mgSongRequests += 1
    const page = Number(paramOf(url, 'pageNo')) || 1
    if (mgDetailPaged) {
      body = pageFixture({ 1: mgSingerPageOne, 2: mgSingerPageTwo, 3: mgSingerPageEmpty }, page)
    } else if (mgFilteredPaged && (decoded.includes('%22song%22%3A1') || decoded.includes('"song":1'))) {
      body = pageFixture(mgSongsPaged, page)
    } else if (mgFilteredPaged && (decoded.includes('%22album%22%3A1') || decoded.includes('"album":1'))) {
      body = pageFixture(mgAlbumsPaged, page)
    } else {
      body = decoded.includes('%22singer%22%3A1') || decoded.includes('"singer":1') ? mgSearch
        : decoded.includes('%22album%22%3A1') || decoded.includes('"album":1') ? mgAlbums
          : mgSongs
    }
  }
  return { status: 200, headers: {}, body: typeof body === 'string' ? body : JSON.stringify(body) }
}

let finishCall
const sandbox = {
  console,
  __lx_msdk_crypto__: (op, raw) => {
    const payload = JSON.parse(raw)
    if (op === 'md5Hex') return JSON.stringify({ ok: true, value: createHash('md5').update(payload.text).digest('hex') })
    if (op === 'sha1Hex') return JSON.stringify({ ok: true, value: createHash('sha1').update(payload.text).digest('hex') })
    if (op === 'aesEncrypt') return JSON.stringify({ ok: true, value: aesEncrypt(payload) })
    return JSON.stringify({ ok: false, error: `unsupported crypto op: ${op}` })
  },
  __lx_msdk_http_cancel__: () => {},
  __lx_msdk_http__: (id, raw) => {
    const fixture = fixtureFor(raw)
    queueMicrotask(() => sandbox.__lx_msdk_http_done__(id, JSON.stringify(fixture)))
  },
  __lx_msdk_call_done__: (_, json) => finishCall(json),
}
sandbox.globalThis = sandbox
vm.createContext(sandbox)
vm.runInContext(code, sandbox)

const call = async (source, module, method, args) => {
  const result = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('smoke timeout')), 3000)
    finishCall = value => {
      clearTimeout(timer)
      resolve(value)
    }
    sandbox.__lx_msdk_call__(1, source, module, method, JSON.stringify(args))
  })
  const payload = JSON.parse(result)
  assert.ok(payload.ok, `${source}.${module}.${method} failed: ${payload.error}`)
  return payload.result
}

const hot = await call('kw', 'hotSearch', 'getList', [])
assert.equal(hot.list[0], '测试热词')

const sources = ['kw', 'kg', 'tx', 'wy', 'mg']
const artistFor = source => ({
  id: source === 'kw' ? '336' : source === 'kg' ? '3520' : source === 'tx' ? 'tx-artist-1' : source === 'wy' ? '1' : '112',
  name: '周杰伦',
  img: cover,
  source,
})
const albumFor = source => ({
  id: source === 'kw' ? 'kw-album-1'
    : source === 'kg' ? '7001'
      : source === 'tx' ? 'tx-album-1'
        : source === 'wy' ? '2' : 'mg-album-1',
  name: '叶惠美',
  img: albumCover,
  source,
})

const searchTotals = { kw: 1, kg: 40, tx: 1, wy: 1, mg: 2 }

for (const source of sources) {
  const result = await call(source, 'artist', 'search', ['周杰伦', 1, 20])
  assert.equal(result.list[0].name, '周杰伦', `${source} search name`)
  assert.equal(result.list[0].source, source, `${source} search source`)
  assert.ok(result.list[0].id, `${source} search id`)
  assert.ok(result.list[0].img, `${source} search img`)
  assert.equal(result.total, searchTotals[source], `${source} search total`)
  assert.equal(result.allPage, source === 'kg' ? 2 : 1, `${source} search allPage`)
}

const kgSearchData = kgSearch.data
kgSearch.data = [{ singerid: 3521, singername: '无图艺人' }]
const kgMissingImage = await call('kg', 'artist', 'search', ['无图艺人', 1, 20])
kgSearch.data = kgSearchData
assert.equal(kgMissingImage.list[0].img, null, 'kg search without image must not use placeholder cover')

await assert.rejects(call('kw', 'artist', 'search', ['__unsafe__', 1, 20]))
assert.equal(sandbox.__unsafe_eval__, undefined, 'malformed kuwo body must not be executed')

for (const source of sources) {
  const detail = await call(source, 'artist', 'detail', [artistFor(source)])
  assert.equal(detail.name, '周杰伦', `${source} detail name`)
  assert.equal(detail.source, source, `${source} detail source`)
  assert.ok(detail.id, `${source} detail id`)
  assert.ok(Array.isArray(detail.infos), `${source} detail infos`)
  assert.ok(detail.infos.length > 0, `${source} detail info count`)
}

await assert.rejects(
  call('mg', 'artist', 'detail', [{ ...artistFor('mg'), id: '999' }]),
  /mg artist detail failed/
)

for (const source of sources) {
  const songs = await call(source, 'artist', 'songs', [artistFor(source), 1, 20])
  assert.equal(songs.list[0].name, '晴天', `${source} songs name`)
  assert.equal(songs.list[0].source, source, `${source} songs source`)

  const albums = await call(source, 'artist', 'albums', [artistFor(source), 1, 20])
  assert.equal(albums.list[0].name, '叶惠美', `${source} albums name`)
  assert.equal(albums.list[0].source, source, `${source} albums source`)
  assert.ok(albums.list[0].id, `${source} albums id`)

  if (source === 'mg') {
    assert.ok(songs.list.every(song => song.singer.includes('周杰伦')), 'mg songs must be filtered by artist')
    assert.ok(albums.list.every(album => album.author === '周杰伦'), 'mg albums must be filtered by artist')
  }
}

wyCallIndex = 2
for (const source of sources) {
  const albumSongs = await call(
    source,
    'artist',
    'albumSongs',
    [artistFor(source), albumFor(source), 1, 10]
  )
  assert.equal(albumSongs.list[0].name, '晴天', `${source} album songs name`)
  assert.equal(albumSongs.list[0].source, source, `${source} album songs source`)
  assert.equal(albumSongs.list[0].albumName, '叶惠美', `${source} album songs album`)
}

mgSongRequests = 0
const cachedMgAlbumSongs = await call(
  'mg',
  'artist',
  'albumSongs',
  [artistFor('mg'), albumFor('mg'), 1, 10]
)
assert.equal(cachedMgAlbumSongs.list[0].name, '晴天', 'cached mg album songs name')
assert.equal(mgSongRequests, 0, 'mg albumSongs must reuse cached full song list')

kwSongRequests = 0
const cachedKwAlbumSongs = await call(
  'kw',
  'artist',
  'albumSongs',
  [artistFor('kw'), albumFor('kw'), 1, 10]
)
assert.equal(cachedKwAlbumSongs.list[0].name, '晴天', 'cached kw album songs name')
await call('kw', 'artist', 'albumSongs', [artistFor('kw'), albumFor('kw'), 2, 1])
assert.equal(kwSongRequests, 0, 'kw albumSongs must reuse cached full artist song list')

kwPagedSongs = true
const pagedArtist = { ...artistFor('kw'), id: 'kw-artist-paged' }
const pagedAlbumSongs = await call('kw', 'artist', 'albumSongs', [pagedArtist, albumFor('kw'), 2, 1])
assert.equal(pagedAlbumSongs.list.length, 1, 'album songs second page size')
assert.equal(pagedAlbumSongs.list[0]?.name, '稻香', 'album songs must use later artist pages')
kwPagedSongs = false

kgBusinessError = true
await assert.rejects(
  call('kg', 'artist', 'songs', [artistFor('kg'), 1, 20]),
  /kg business error/
)
kgBusinessError = false

wyBusinessError = true
await assert.rejects(
  call('wy', 'artist', 'songs', [artistFor('wy'), 1, 20]),
  /wy business error/
)
wyBusinessError = false

mgDetailPaged = true
const pagedMgDetail = await call('mg', 'artist', 'detail', [artistFor('mg')])
assert.equal(pagedMgDetail.id, '112', 'mg detail must search beyond first page')
mgDetailPaged = false

mgFilteredPaged = true
const pagedMgSongs = await call('mg', 'artist', 'songs', [artistFor('mg'), 1, 20])
assert.equal(pagedMgSongs.list.length, 1, 'mg songs filtered list size')
assert.equal(pagedMgSongs.list[0]?.name, '晴天', 'mg songs must collect later artist pages')
assert.equal(pagedMgSongs.total, 1, 'mg songs total must count filtered songs')
assert.equal(pagedMgSongs.allPage, 1, 'mg songs allPage must count filtered songs')
const pagedMgAlbums = await call('mg', 'artist', 'albums', [artistFor('mg'), 1, 20])
assert.equal(pagedMgAlbums.list.length, 1, 'mg albums filtered list size')
assert.equal(pagedMgAlbums.list[0]?.name, '叶惠美', 'mg albums must collect later artist pages')
assert.equal(pagedMgAlbums.total, 1, 'mg albums total must count filtered albums')
assert.equal(pagedMgAlbums.allPage, 1, 'mg albums allPage must count filtered albums')
mgFilteredPaged = false

console.log('smoke ok: artist contract verified')

const pending = new Map()
let nextId = 1

function request(url, options = {}) {
  const id = nextId++
  const headers = { Accept: 'application/json', ...(options.headers || {}) }
  const payload = { url, method: (options.method || 'get').toUpperCase(), headers }
  if (options.timeout) payload.timeout = options.timeout

  if (options.form) {
    headers['Content-Type'] = 'application/x-www-form-urlencoded'
    payload.body = Object.entries(options.form)
      .map(([key, value]) => `${encodeURIComponent(key)}=${encodeURIComponent(value)}`)
      .join('&')
  } else if (options.body != null) {
    if (typeof options.body === 'string') {
      payload.body = options.body
    } else {
      headers['Content-Type'] = headers['Content-Type'] || 'application/json'
      payload.body = JSON.stringify(options.body)
    }
  }

  let resolveFn
  let rejectFn
  const promise = new Promise((resolve, reject) => {
    resolveFn = resolve
    rejectFn = reject
  })
  pending.set(id, { resolve: resolveFn, reject: rejectFn })

  globalThis.__lx_msdk_http__(id, JSON.stringify(payload))

  return {
    promise: promise.then(resp => {
      if (resp.error) throw new Error(resp.error)
      let body = resp.body
      try { body = JSON.parse(body) } catch (e) {}
      return {
        statusCode: resp.status,
        statusMessage: '',
        headers: resp.headers || {},
        body,
        url,
      }
    }),
    cancelHttp() {
      const ctx = pending.get(id)
      if (!ctx) return
      pending.delete(id)
      globalThis.__lx_msdk_http_cancel__(id)
      ctx.reject(new Error('Aborted'))
    },
  }
}

globalThis.__lx_msdk_http_done__ = (id, json) => {
  const ctx = pending.get(id)
  if (!ctx) return
  pending.delete(id)
  try {
    ctx.resolve(JSON.parse(json))
  } catch (error) {
    ctx.reject(error)
  }
}

export const httpFetch = (url, options) => request(url, options)

export const httpGet = (url, options, callback) => {
  if (typeof options === 'function') {
    callback = options
    options = {}
  }
  const current = request(url, { ...(options || {}), method: 'get' })
  current.promise
    .then(resp => callback(null, resp, resp.body))
    .catch(error => callback(error, null, null))
}

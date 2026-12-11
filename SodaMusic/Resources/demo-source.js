/*!
 * @name 示例音源（本地测试）
 * @description 演示洛雪 LX 自定义源协议：注册 request 处理器，解析 musicUrl 并返回直链
 * @version 1.0.0
 * @author SodaMusic
 * @repository https://example.com
 *
 * 用法：在 App 里「我的 → 音源管理 → 导入 js 文件」选中本文件即可。
 * 下面返回的是占位地址，真接一个平台接口时把 pickUrl 换成真实请求。
 */

const { EVENT_NAMES, on, request } = globalThis.lx

/**
 * 真源一般长这样：
 *   const url = `https://api.xxx.com/url?id=${musicInfo.songmid}&quality=${quality}`
 *   return new Promise((resolve, reject) => {
 *     request(url, { method: 'GET', headers: { ... } }, (err, resp) => {
 *       if (err) return reject(new Error(err))
 *       const body = JSON.parse(resp.body)
 *       resolve(body.data.url)
 *     })
 *   })
 */
function pickUrl(musicInfo, quality) {
  const id = musicInfo.songmid || musicInfo.id || musicInfo.name
  return `https://cdn.example.com/${encodeURIComponent(String(id))}-${quality}.mp3`
}

on(EVENT_NAMES.request, ({ source, action, info }) => {
  switch (action) {
    case 'musicUrl':
      // 返回字符串或 Promise 都行，App 会 await
      return Promise.resolve(pickUrl(info.musicInfo, info.type))
    default:
      return Promise.reject(new Error('unsupported action: ' + action))
  }
})

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const src = resolve(here, '../../../lx-music-mobile/src/theme/themes/themes.ts')
const out = resolve(here, '../../LxMusic/Resources/themes.json')

let text = readFileSync(src, 'utf8')
text = text.replace(/\/\*[\s\S]*?\*\//g, '')          // 块注释
text = text.replace(/^\s*\/\/.*$/gm, '')              // 行注释
text = text.replace(/export\s+default\s*/, '')        // export default
text = text.replace(/\s+as\s+const\s*$/, '')          // TypeScript as const
text = text.replace(/;\s*$/, '')                      // 结尾分号
const themes = JSON.parse(text)
if (!Array.isArray(themes) || themes.length !== 16) {
  throw new Error(`expected 16 themes, got ${themes.length}`)
}
mkdirSync(dirname(out), { recursive: true })
writeFileSync(out, JSON.stringify(themes))
console.log(`wrote ${themes.length} themes -> ${out}`)
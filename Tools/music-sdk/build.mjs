import { build } from 'esbuild'
import { fileURLToPath } from 'node:url'
import path from 'node:path'

const toolsDir = path.dirname(fileURLToPath(import.meta.url))
const root = path.resolve(toolsDir, '../..')
const vendor = path.join(root, 'Vendor/music-sdk')

await build({
  absWorkingDir: toolsDir,
  entryPoints: [path.join(toolsDir, 'entry.js')],
  outfile: path.join(root, 'LxMusic/Resources/music-sdk.js'),
  bundle: true,
  format: 'iife',
  platform: 'browser',
  target: ['safari15'],
  nodePaths: [path.join(toolsDir, 'node_modules')],
  inject: [path.join(toolsDir, 'inject-buffer.js')],
  define: {
    global: 'globalThis',
    'process.env.NODE_ENV': '"production"',
  },
  alias: {
    '@': path.join(vendor, 'src'),
    'react-native-quick-md5': path.join(vendor, 'shims/quick-md5.js'),
    'react-native-quick-base64': path.join(vendor, 'shims/quick-base64.js'),
  },
  legalComments: 'none',
  logLevel: 'info',
})

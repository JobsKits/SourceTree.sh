// Build only from indexed blobs, never from an untracked local directory.
import { execFileSync } from 'node:child_process'
import { mkdirSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'

const repo = fileURLToPath(new URL('../../', import.meta.url))
const source = '官网/'
const assets = [
  'index.html', 'style.css', 'app.js', 'Scene.runtime.js', 'Preview.png', 'Vendor/LICENSE',
  'Screenshots/macOS/flutter-setup.png',
  'Screenshots/macOS/flutter-running.png', 'Screenshots/macOS/flutter-running.webp',
  'Screenshots/Windows/flutter-setup.png',
  'Screenshots/macOS/custom-actions.png',
  'Screenshots/Windows/custom-actions.png',
]
const git = (args,input) => execFileSync('git',args,{cwd:repo,input,maxBuffer:8*1024*1024})
const list = git(['ls-files','--stage','-z','--',source]).toString().split('\0').filter(Boolean)
const index = new Map(list.map(row=>{
  const [mode,sha,stage] = row.slice(0,row.indexOf('\t')).split(' ')
  const path = row.slice(row.indexOf('\t')+1)
  assert.equal(stage,'0',path)
  return [path,{mode,sha}]
}))
const attr = git(['check-attr','--cached','-z','--stdin','jobs-pages'],[...index.keys()].join('\0')+'\0').toString().split('\0')
const publish = []
for(let i=0;i<attr.length-1;i+=3) if(attr[i+2]==='set') publish.push(attr[i])
assert.deepEqual(publish.sort(),assets.map(file=>source+file).sort(),'Git attributes must match the complete public file list')
const blobs = new Map()
for(const file of assets){
  const {mode,sha} = index.get(source+file)
  assert.equal(mode,'100644','Expected a regular file: '+file)
  const blob = git(['cat-file','blob',sha])
  assert(blob.length > 0 && !blob.toString('utf8',0,80).includes('git-lfs.github.com/spec'),file)
  blobs.set(file,blob)
}
const html = blobs.get('index.html').toString()
assert(html.includes('<h1') && html.includes('class="item"'),'Missing directory')
assert(html.includes('src="./Scene.runtime.js"') && !html.includes('type="importmap"'))
for (const [tag] of html.matchAll(/<a\b[^>]*\shref="(?:https?:)?\/\/[^"]+"[^>]*>/gi)) {
  assert(tag.includes('target="_blank"') && /\srel="[^"]*\bnoopener\b/.test(tag), 'External link must open separately: '+tag)
}
const cards = [...html.matchAll(/<article class="item"[^>]*>([\s\S]*?)<\/article>/g)]
assert(cards.length>0, 'Expected feature cards')
const names = new Set()
for (const [,card] of cards) {
  const title = card.match(/<h3>([^<]+)<\/h3>/)?.[1]
  assert(title && !names.has(title) && card.includes('class="glyph"'), title)
  names.add(title)
  const platforms = new Set()
  for (const [,tag,platform] of card.matchAll(/<(a href="[^"]+"[^>]*|button [^>]*data-local="[^"]+")><svg[^>]*>.*?<\/svg>(MacOS|WindowsOS)<svg/g)) {
    assert(!platforms.has(platform),title)
    platforms.add(platform)
    if (tag.startsWith('button')) {
      assert(card.includes('<template>') && tag.endsWith('/README.md"') && !tag.includes('://'), title)
      continue
    }
    const url = new URL(tag.split('"')[1])
    assert.equal(url.origin,'https://github.com')
    assert(url.pathname.startsWith('/JobsKits/SourceTree.sh/tree/main/SourceTree@'+platform) && !url.hash && !url.search, url.href)
  }
  assert(platforms.size === (['Xcode','iOS Simulator'].includes(title) ? 1 : 2), title)
}
for(const ref of html.matchAll(/(?:src|href)="([^"]+)"/g)){
  const url=ref[1]
  if(url.startsWith('#')||url.startsWith('https://github.com/JobsKits/')) continue
  assert(url.startsWith('./') && blobs.has(url.slice(2)),url)
}
assert(process.argv[2], 'Pass a new output directory')
const dest = resolve(process.argv[2])
mkdirSync(dest)
for(const [file,data] of blobs){
  const output = join(dest,file)
  mkdirSync(dirname(output),{recursive:true})
  writeFileSync(output,data,{flag:'wx'})
}
console.log('GitHub Pages:',source,blobs.size,'static files')

// Replay native calibration samples locally. The live URL stays in the browser.
'use strict'
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const {chromium} = require('playwright')
const {liveCheck,calibrationClicks} = require('./browser.cjs')

async function panelScreenshot(page,physical,panel,file) {
  const viewport = page.viewportSize()
  const scale = await page.evaluate(()=>{
    const {scene}=window.ctView.current()
    return scene.pixelScale
  })
  assert(Number.isFinite(scale) && scale>0,'Missing scene pixel scale')
  const [x,y,w,h]=panel
  const left=Math.round(x*scale), top=Math.round(y*scale)
  const clip={x:left,y:top,width:Math.round(w*scale),height:Math.round(h*scale)}
  assert(clip.x>=0 && clip.y>=0 && clip.width>0 && clip.height>0 &&
    clip.x+clip.width<=physical[0] && clip.y+clip.height<=physical[1],'Panel crop outside physical viewport')
  await page.setViewportSize({width:physical[0],height:physical[1]})
  try {
    await page.evaluate(scale=>{
      document.body.classList.add('comparing')
      const style=document.createElement('style')
      style.id='calibration-scale'
      style.textContent=`.comparing #scene {transform:scale(${scale}) !important}`
      document.head.append(style)
    },scale)
    await page.evaluate(()=>window.ctView.ready())
    await page.screenshot({path:file,clip,animations:'disabled'})
  } finally {
    await page.evaluate(()=>{
      document.body.classList.remove('comparing')
      document.querySelector('#calibration-scale').remove()
    })
    await page.setViewportSize(viewport)
    await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))))
  }
}

async function measure(page) {
  return page.evaluate(()=>{
    const root=document.querySelector('#scene')
    const {scene}=window.ctView.current()
    const scale=root.getBoundingClientRect().width/scene.width
    const labels=[...root.querySelectorAll('.label')].filter(label=>label.textContent==='Clipped at right edge')
    if (labels.length!==1) throw Error('Calibration text missing or ambiguous')
    const range=document.createRange()
    range.selectNodeContents(labels[0])
    const textWidth=range.getBoundingClientRect().width/scale
    const tab=scene.nodes.find(node=>node.name==='VisualCalibrationTab')
    const tabWidth=tab ? root.querySelector(`.node[data-id="${tab.id}"]`).getBoundingClientRect().width/scale : null
    const warnings=window.ctView.diagnostics().warnings.map(w=>w.detail.split(' · ')[0])
    return {textWidth,tabWidth,warnings}
  })
}

async function main() {
  const input=JSON.parse(fs.readFileSync(0,'utf8'))
  const {client,tests,clicks,physical,panel}=input
  input.dir=path.resolve(input.dir)
  const browser=await chromium.launch()
  try {
    let result
    const ops=await liveCheck(browser,client,'tests/visual-calibration','visual calibration panel','ready',async(page,url)=>{
      await page.goto(url.href)
      await page.evaluate(()=>window.ctView.ready())
      const before=await measure(page)
      await panelScreenshot(page,physical,panel,path.join(input.dir,'before.png'))
      const receivers=await calibrationClicks(page,clicks)
      const after=await measure(page)
      await panelScreenshot(page,physical,panel,path.join(input.dir,'after.png'))
      result={receivers,textWidth:after.textWidth,tabWidth:after.tabWidth,
        warnings:[...new Set([...before.warnings,...after.warnings])]}
    },tests,input)
    assert.deepEqual(ops,[...clicks.map(()=> 'click'),'resume'],'Recorded click count differs')
    if (input.native) {
      const {extractPanel}=require('./panel.cjs')
      const page=await browser.newPage()
      try {
        const scale=physical[1]/768
        const width=Math.round(panel[2]*scale), height=Math.round(panel[3]*scale)
        result.native=[]
        for (const filename of input.native) {
          const panel=await extractPanel(page,filename,width,height).catch(()=>{
            const phase=result.native.length ? 'after' : 'before'
            throw new assert.AssertionError({message:'Cannot isolate the '+phase+' panel. Use a native-resolution PNG with the full black border.'})
          })
          assert(!result.native.includes(panel),'Before and after panels are identical')
          result.native.push(panel)
        }
      } finally {
        await page.close()
      }
    }
    process.stdout.write(JSON.stringify(result)+'\n')
  } finally {
    await browser.close()
  }
}
main().catch(error=>{
  // Playwright errors can contain private URLs and addon content.
  console.error(error instanceof assert.AssertionError ? error.message : 'Calibration browser replay failed')
  process.exitCode=1
})

// One immutable checkpoint. No server, trusted viewer code only.
'use strict'
const fs=require('node:fs')
const {chromium}=require('playwright')
const {htmlFor}=require('./compare.cjs')
const {observe}=require('./observe.cjs')
async function verify({data,visual,targetId}) {
  const {width,height}=data.runs[0].scenes[0]
  if (![width,height].every(v=>Number.isInteger(v)&&v>0&&v<=8192)||width*height>33554432)
    throw Error('Invalid viewport')
  const browser=await chromium.launch({headless:true})
  try {
    const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,locale:'en-US',timezoneId:'UTC'})
    const errors=[]
    page.on('pageerror',e=>errors.push(e.message))
    await page.route('**/*',route=>route.abort())
    await page.setContent(htmlFor(data))
    await page.evaluate(async ()=>{
      document.body.classList.add('comparing')
      window.actions=[]
      window.ctSend=async event=>{window.actions.push(event);return {done:true}}
      await window.ctView.show(0,0)
    })
    const checks=await observe(page,targetId,visual)
    const result={checks,chromium:browser.version()}
    if (visual.input && checks.every(c=>c.status==='pass')) {
      const point=checks.find(c=>c.point)?.point
      if (!point) throw Error('No browser hit point')
      await page.mouse.click(point.x,point.y)
      await page.evaluate(()=>window.ctView.idle())
      const events=await page.evaluate(()=>window.actions)
      if (events.length===1 && events[0].op==='click' && events[0].id===targetId) result.event=events[0]
      else checks.push({id:visual.input.id,status:'fail',detail:'No unique browser click on the bound target'})
    }
    if (errors.length) throw Error(errors.join('\n'))
    if (checks.some(c=>c.status!=='pass')) {
      const box=await page.locator('#scene .node[data-id="'+targetId+'"]').boundingBox({timeout:750}).catch(()=>null)
      if (box && box.width>0 && box.height>0) {
        const x=Math.max(0,Math.floor(box.x)-20), y=Math.max(0,Math.floor(box.y)-20)
        const clip={x,y,width:Math.min(width-x,Math.ceil(box.width)+40),height:Math.min(height-y,Math.ceil(box.height)+40)}
        if (clip.width>0 && clip.height>0) result.crop=(await page.screenshot({clip})).toString('base64')
      }
    }
    return result
  } finally { await browser.close() }
}
if (require.main===module) {
  verify(JSON.parse(fs.readFileSync(0,'utf8'))).then(result=>process.stdout.write(JSON.stringify(result)))
    .catch(error=>{console.error(error.message);process.exitCode=2})
}
module.exports={verify}

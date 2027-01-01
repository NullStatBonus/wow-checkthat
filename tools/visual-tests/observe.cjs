'use strict'
const assert=require('node:assert/strict')
const {chromium}=require('playwright')
const {htmlFor}=require('../visual/compare.cjs')
const {observe}=require('../visual/observe.cjs')
const frame={id:1,kind:'Button',x:20,y:20,w:180,h:50,level:1,text:'Go',mouse:true}
const label={id:2,parent:1,kind:'FontString',x:20,y:20,w:180,h:50,level:2,text:'Ready'}
const cover={id:3,kind:'Texture',x:20,y:20,w:180,h:50,level:3,color:[1,0,0,1]}
const scene={width:320,height:180,nodes:[frame,label]}
const data={format:1,live:true,runs:[{client:'forever',build:'test',name:'test',scenes:[scene],steps:[{label:'Ready',scene:0,time:1,kind:'assert'}]}]}
async function wrapping(browser) {
  const page=await browser.newPage({viewport:{width:640,height:360}})
  try {
    const caption='LibThatThat-1.0  embedded 15  active 15  matching'
    for (const client of ['era','forever']) for (const [uiScale,pixelScale] of [[1,1.25],[.75,.973559]]) {
      const line=Math.round(12*pixelScale), fontEstimate={size:(line+1)/pixelScale,lineHeight:line/pixelScale}
      const base={kind:'FontString',x:20,w:280,h:24,level:1,size:12,wrap:true,align:'LEFT',text:caption}
      const nodes=[
        {...base,id:1,y:30,fontEstimate},
        {...base,id:2,y:75,h:12,fontEstimate},
        {...base,id:3,y:110},
        {...base,id:4,y:155,fontEstimate,text:'First line\nSecond line\nThird line'},
        {...base,id:5,y:200,fontEstimate,text:'W'.repeat(65)},
      ]
      const scene={width:640,height:360,uiScale,pixelScale,nodes}
      const data={format:1,complete:true,runs:[{client,build:'test',name:'wrap',scenes:[scene],steps:[{label:'wrap',scene:0,time:1,kind:'assert'}]}]}
      await page.goto('about:blank')
      await page.setContent(htmlFor(data))
      await page.evaluate(async()=>{document.body.classList.add('comparing');await window.ctView.show(0,0)})
      const metrics=await page.evaluate(()=>[...document.querySelectorAll('#scene .node')].map(el=>{
        const label=el.querySelector('.label'), range=document.createRange()
        range.selectNodeContents(label)
        return {wrap:getComputedStyle(el).whiteSpace, width:label.scrollWidth, lines:new Set([...range.getClientRects()].map(r=>r.top)).size}
      }))
      assert.equal(metrics[0].wrap,'pre-wrap',`${client} ${uiScale} calibrated two-line wrap`)
      assert.equal(metrics[0].lines,2)
      assert.equal(metrics[0].width,280)
      assert.equal(metrics[1].wrap,'pre')
      assert.equal(metrics[1].lines,1)
      assert.equal(metrics[2].wrap,'pre-wrap')
      const checks={checks:[{id:'fits',kind:'fits'}]}
      assert.equal((await observe(page,1,checks))[0].status,'pass',`${client} ${uiScale} calibrated two-line label`)
      for (const id of [2,4,5]) assert.equal((await observe(page,id,checks))[0].status,'fail',`${client} ${uiScale} overflow ${id}`)
      assert.equal((await observe(page,3,checks))[0].status,'pass',`${client} ${uiScale} ordinary two-line label`)
      const verdict=await observe(page,1,{checks:[{id:'text',kind:'text',equals:caption},{id:'fits',kind:'fits'}]})
      assert.deepEqual(verdict.map(c=>c.status),['pass','pass'])
      await page.addStyleTag({content:'#scene [data-id=\"1\"] {clip-path:inset(0px 0px 6px 0px)}'})
      assert.deepEqual((await observe(page,1,{checks:[{id:'text',kind:'text',equals:caption},{id:'fits',kind:'fits'}]})).map(c=>c.status),['fail','fail'])
    }
  } finally {await page.close()}
}

async function main() {
  const browser=await chromium.launch()
  try {
    const page=await browser.newPage()
    const load=async()=>{await page.goto('about:blank');await page.setContent(htmlFor(data));await page.evaluate(()=>window.ctView.ready())}
    const checks=[{id:'text',kind:'text',equals:'Ready'},{id:'center',kind:'centered',withinPixels:2},{id:'fits',kind:'fits'},{id:'paint',kind:'painted'}]
    const visual={subject:'uniqueTextChild',checks}
    const statuses=async()=>Object.fromEntries((await observe(page,1,visual)).map(v=>[v.id,v.status]))
    const self={checks:[{id:'hit',kind:'receivesPointer'}]}
    await load()
    assert.deepEqual(await statuses(),{text:'pass',center:'pass',fits:'pass',paint:'pass'})
    assert.equal((await observe(page,1,self))[0].status,'pass')
    await page.addStyleTag({content:'#scene [data-id="2"] .label {text-align:left; transform: translateX(20px)}'})
    assert.equal((await statuses()).center,'fail')
    await load()
    await page.addStyleTag({content:'#scene [data-id="2"] {width:7px!important}'})
    assert.equal((await statuses()).fits,'fail')
    await load()
    // A fractional shortage can ellipsize text while integer widths still agree.
    const fractional=await page.locator('[data-id="2"] .label').evaluate(el=>{
      // Font fallback differs by platform. Avoid straddling a rounding boundary.
      for (const spacing of ['0','0.1px']) {
        el.style.letterSpacing=spacing
        el.style.width='auto'
        const width=parseFloat(getComputedStyle(el).width)
        el.style.width=(width-.125)+'px'
        if (el.scrollWidth===el.clientWidth) return true
      }
    })
    assert.ok(fractional,'exercise overflow below integer resolution')
    const clipped=await statuses()
    assert.equal(clipped.text,'fail')
    assert.equal(clipped.fits,'fail')
    await load()
    // Clipping half of the label must not pass merely because some glyphs still paint.
    await page.addStyleTag({content:'#scene [data-id="2"] {clip-path:inset(0px 90px 0px 0px)}'})
    // Repeat: Chromium redraws the restored text one color level off only in some runs (#1294).
    for (let i=0;i<8;i++) assert.deepEqual(await statuses(),{text:'fail',center:'fail',fits:'fail',paint:'pass'})
    await page.addStyleTag({content:'#scene [data-id="2"] {clip-path:inset(0px 180px 0px 0px)}'})
    assert.equal((await statuses()).paint,'fail')
    await load()
    await page.addStyleTag({content:'#scene [data-id="1"] {pointer-events:none!important}'})
    assert.equal((await observe(page,1,self))[0].status,'fail')
    await load()
    await page.addStyleTag({content:'#scene [data-id="2"] .label{visibility:hidden}'})
    assert.equal((await statuses()).paint,'fail')
    // One color level more than the background rgb(24,33,43) is still paint.
    scene.nodes=[{...cover,color:[25/255,33/255,43/255,1]}]
    await load()
    assert.equal((await observe(page,3,{checks:[{id:'paint',kind:'painted'}]}))[0].status,'pass')
    scene.nodes=[frame,label,cover]
    await load()
    assert.equal((await statuses()).paint,'fail')
    // Pointer-transparent paint is still a cover; hit remains real DOM target.
    assert.equal((await observe(page,1,self))[0].status,'pass')
    await page.addStyleTag({content:'#scene [data-id="3"] {width:92px!important}'})
    assert.equal((await statuses()).paint,'fail')
    scene.nodes.pop()
    const high={...frame,id:5,level:10,text:'Cover'}
    const hitStatus=async()=> (await observe(page,1,self))[0].status
    const click=async(x,y)=>{
      await page.evaluate(()=>{
        window.sent=[]
        window.ctSend=async event=>{window.sent.push(event);return {done:true}}
      })
      const bounds=await page.locator('#scene').boundingBox()
      await page.mouse.click(bounds.x+x*bounds.width/scene.width,bounds.y+y*bounds.height/scene.height)
      await page.evaluate(()=>window.ctView.idle())
      return (await page.evaluate(()=>window.sent)).find(e=>e.op==='click')?.id
    }
    scene.nodes.push(high)
    await load()
    assert.equal(await hitStatus(),'fail')
    assert.equal(await click(110,45),5)
    high.mouse=false
    await load()
    assert.equal(await hitStatus(),'pass')
    assert.equal(await click(110,45),1)
    high.mouse=true
    high.alpha=0
    await load()
    assert.equal(await hitStatus(),'fail')
    assert.equal((await observe(page,5,{checks:[{id:'paint',kind:'painted'}]}))[0].status,'fail')
    assert.equal(await click(110,45),5)
    high.alpha=1
    high.hitInsets=[36,0,0,0]
    await load()
    assert.equal(await click(30,45),1)
    await load()
    assert.equal(await click(110,45),5)
    scene.nodes.pop()
    scene.nodes.push({...label,id:4})
    await load()
    assert.equal((await statuses()).text,'incomplete')
    scene.nodes.pop()
    // The observer keeps the original logical size. Only the rendered font uses the estimate.
    label.fontEstimate={size:15/1.875,lineHeight:14/1.875}
    await load()
    const styles=await page.locator('#scene [data-id="2"]').evaluate(el=>
      [parseFloat(el.style.fontSize),parseFloat(el.style.lineHeight)])
    assert.equal(styles[0],8)
    assert.ok(Math.abs(styles[1]-14/1.875)<.001)
    assert.match((await observe(page,1,visual)).find(c=>c.id==='fits').detail,/estimated font/i)
    delete label.fontEstimate
    // Chromium can truncate a label while both integer widths still agree.
    const edge={id:6,kind:'FontString',level:2,x:10,y:100,w:300,h:30,size:16,text:'Ready for adventure'}
    scene.nodes.push(edge)
    await load()
    const natural=await page.locator('[data-id="6"] .label').evaluate(label=>{
      document.body.classList.add('comparing')
      const range=document.createRange()
      range.selectNodeContents(label)
      return range.getBoundingClientRect().width
    })
    for (const shortage of [0,.25]) {
      edge.w=natural-shortage
      await load()
      await page.evaluate(()=>document.body.classList.add('comparing'))
      const checks=await observe(page,6,{checks:[{id:'fit',kind:'fits'},{id:'center',kind:'centered',withinPixels:32}]})
      const overflow=await page.evaluate(()=>window.ctView.diagnostics().errors.some(e=>e.id===6&&e.code==='overflow'))
      assert.deepEqual([...checks.map(c=>c.status),overflow],shortage?['fail','fail',true]:['pass','pass',false])
    }
    scene.nodes.pop()
    // Both measured Forever tab centers occupy one column in a 64-pixel atlas.
    // The neighboring red column must not bleed into the stretched green strip.
    data.assets={strip:await page.evaluate(()=>{
      const canvas=document.createElement('canvas'), ctx=canvas.getContext('2d')
      canvas.width=64
      canvas.height=128
      ctx.fillStyle='#f00'
      ctx.fillRect(0,0,64,128)
      ctx.fillStyle='#0f0'
      ctx.fillRect(0,1,1,36)
      return canvas.toDataURL()
    })}
    scene.nodes.push({id:7,kind:'Texture',level:1,x:220,y:100,w:18,h:36,
      atlas:'_uiframe-tab-center',asset:'strip',uv:[0,1/64,1/128,37/128]})
    await load()
    await page.evaluate(()=>document.body.classList.add('comparing'))
    const shot=await page.locator('#scene [data-id="7"]').screenshot()
    const green=await page.evaluate(async src=>{
      const img=new Image()
      img.src='data:image/png;base64,'+src
      await img.decode()
      const ctx=document.createElement('canvas').getContext('2d')
      ctx.drawImage(img,0,0)
      const pixels=ctx.getImageData(0,0,img.width,img.height).data
      let count=0
      for (let i=0;i<pixels.length;i+=4) if (pixels[i]===0 && pixels[i+1]===255) count++
      return count
    },shot.toString('base64'))
    assert.equal(green,18*36)
    scene.nodes.pop()
    // The asset resolver recognizes the sfnt header, but Chromium rejects the missing tables.
    data.assets={badFont:'data:font/ttf;base64,AAEAAAAAAAAAAAAA'}
    const badFont={id:6,kind:'FontString',x:220,y:100,w:80,h:30,level:2,
      text:'Custom',font:'Fonts/Custom.ttf',fontAsset:'badFont',size:14}
    scene.nodes.push(badFont)
    await load()
    await page.evaluate(async()=>{
      document.body.classList.add('comparing')
      await window.ctView.show(0,0)
    })
    assert.equal(await page.evaluate(()=>[...document.fonts][0].status),'error')
    const fontChecks={checks:[{id:'fit',kind:'fits'},{id:'paint',kind:'painted'}]}
    const fontStatuses=(await observe(page,6,fontChecks)).map(c=>c.status)
    assert.deepEqual(fontStatuses,['incomplete','incomplete'])
    const unrelated=await observe(page,1,visual)
    assert.deepEqual(Object.fromEntries(unrelated.map(c=>[c.id,c.status])),{text:'pass',center:'pass',fits:'pass',paint:'pass'},JSON.stringify(unrelated))
    scene.nodes.pop()
    delete data.assets
    label.approx='Estimated intrinsic text size'
    await load()
    assert.equal((await statuses()).fits,'incomplete')
    // The second line of the Forever scroll sample is wider than the harness estimate.
    Object.assign(label,{text:'Top edge\nLower edge',x:20,y:20,w:32,h:28,size:14,
      intrinsicX:0,wrap:true,clip:[20,28,112,24]})
    await load()
    const scroll = await page.locator('[data-id="2"] .label').evaluate(el => {
      const range=document.createRange()
      range.selectNodeContents(el)
      const lines=[...range.getClientRects()].filter(r=>r.width>0)
      return {lines:lines.length, width:el.clientWidth, clip:getComputedStyle(el.parentElement).clipPath}
    })
    assert.ok(scroll.width>32 && scroll.lines===2,JSON.stringify(scroll))
    assert.match(scroll.clip,/^inset\(8px/)
    assert.equal((await statuses()).fits,'incomplete')
    await wrapping(browser)
    console.log('Browser observations passed')
  } finally {await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1})

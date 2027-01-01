// Run with Node and optional Playwright in the module search path.
'use strict'
const assert=require('node:assert/strict')
const fs=require('node:fs')
const os=require('node:os')
const path=require('node:path')
const {once}=require('node:events')
const {spawn,spawnSync}=require('node:child_process')
const {chromium}=require('playwright')
const {htmlFor}=require('../visual/compare.cjs')
const {observe}=require('../visual/observe.cjs')

const button={id:1,kind:'Button',name:'Go',text:'Go',x:20,y:30,w:80,h:24,level:1,mouse:true}
const text={id:2,kind:'FontString',text:'|cffff5500Ready|r',x:110,y:30,w:80,h:24,level:1}
const scene={width:320,height:180,nodes:[button,text]}
const run={client:'era',build:'test',name:'<fixture> & </script>',file:'sample.lua',scenes:[scene],steps:[{label:'Ready',scene:0,time:1,kind:'assert'}]}
const data={format:1,complete:true,runs:[run]}
// Start the real runner only in this opt-in suite. Keep the private session URL out of logs.
async function liveCheck(browser,client,addon,name,checkpoint,drive,tests,options={}) {
  const dir=options.dir || fs.mkdtempSync(path.join(os.tmpdir(),'ct-live-'))
  const args=['test',addon,'--client',client,'--name',name,
    '--live','--pause-at',checkpoint,'--render',dir]
  if (tests) args.push('--tests',tests)
  if (options.art) args.push('--art',options.art)
  if (options.wow) args.push('--wow',options.wow)
  const cwd=path.resolve(__dirname,'../..')
  const win=process.platform==='win32'
  const python=options.python || (win?'python':null)
  const child=spawn(python || 'tools/ct',python?['tools/ct.py',...args]:args,
    {cwd,timeout:90000,stdio:['ignore','ignore','pipe']})
  const status=once(child,'close')
  const page=await browser.newPage()
  try {
    const lines=require('node:readline').createInterface({input:child.stderr})
    let url
    for await (const line of lines) {
      if (line.startsWith('CheckThat live: ')) {
        url=new URL(line.slice('CheckThat live: '.length))
        break
      }
    }
    assert(url,'Expected a live checkpoint on '+client)
    assert.equal(url.hostname,'127.0.0.1')
    await drive(page,url)
    await page.locator('#resume').click()
    await page.evaluate(()=>window.ctView.idle())
    assert.equal((await status)[0],0,'Expected successful resume for '+name+' on '+client)
    const events=JSON.parse(fs.readFileSync(path.join(dir,'input.json'),'utf8')).events
    return events.filter(e=>e.op!=='hover'&&e.op!=='leave').map(e=>e.op)
  } finally {
    if (child.exitCode===null) child.kill()
    await status
    await page.close()
    if (!options.dir) fs.rmSync(dir,{recursive:true,force:true})
  }
}

async function rowCheck(browser,client) {
  const ops=await liveCheck(browser,client,'examples/RowCheck','last row survives reload','row.select',async(page,url)=>{
    const headers={Origin:url.origin,'X-CheckThat':'input'}
    const post=async(data,expected,h=headers)=>{
      const r=await page.request.post(url.href,{headers:h,data})
      assert.equal(r.status(),expected)
    }
    assert.equal((await page.request.get(url.origin)).status(),404)
    assert.equal((await page.request.get(url.href,{headers:{Host:'invalid'}})).status(),404)
    await post({op:'resume'},403,{...headers,Origin:'http://invalid'})
    await post({op:'resume'},403,{Origin:url.origin})
    await post({op:'unknown'},400)
    await post({op:'advance',seconds:70},400)
    await post({sequence:0,event:{op:'click',id:0,x:0,y:0,button:'LeftButton'}},409)
    await page.goto(url.href)
    await page.getByRole('button',{name:'Select row 12',exact:true}).click({timeout:5000})
    await page.evaluate(()=>window.ctView.idle())
    assert.equal(await page.locator('#error').textContent(),'')
  })
  assert.deepEqual(ops,['click','resume'])
  console.log(client,'session checks, browser click, resume and Lua reload passed')
}

async function calibrationClicks(page,clicks) {
  // A repeated receiver can leave the same label even if the input was never sent.
  await page.evaluate(()=>{
    const send=window.ctSend
    window.calibrationAccepted=0
    window.ctSend=async event=>{
      const result=await send(event)
      if (event.op==='click' && !result.error) window.calibrationAccepted++
      return result
    }
  })
  const receivers=[]
  for (const [x,y] of clicks) {
    const [cx,cy]=await page.locator('#scene').evaluate((root,[x,y])=>{
      const rect=root.getBoundingClientRect(), scene=window.ctView.current().scene
      return [rect.left+x*rect.width/scene.width,rect.top+y*rect.height/scene.height]
    },[x,y])
    await page.mouse.click(cx,cy,{button:'left'})
    await page.evaluate(()=>window.ctView.idle())
    assert.equal(await page.locator('#error').textContent(),'','Live input failed')
    assert.equal(await page.evaluate(()=>window.calibrationAccepted),receivers.length+1,'Expected one accepted click')
    const label=await page.locator('#scene .label').filter({hasText:'Last click:'}).innerText()
    assert.match(label,/^Last click: [a-z-]+$/)
    receivers.push(label.slice('Last click: '.length))
  }
  return receivers
}

async function calibrationCheck(browser,client) {
  // Native 71313 (Era) and 71542 (Forever), rounded to 0.01 top-left scene units.
  const clicks=client==='era'?[
    [1482.13,257.07,'plain'], [1484.80,293.33,'level-high'],
    [1476.80,334.40,'passive-low'], [1476.27,377.07,'alpha-high'],
    [1392.53,404.80,'inset-low'], [1476.80,407.47,'inset-high']
  ]:[
    [1446.40,290.67,'plain'], [1447.47,319.47,'level-high'],
    [1444.80,349.33,'passive-low'], [1442.67,348.80,'passive-low'],
    [1443.20,375.47,'alpha-high'], [1383.47,400.00,'inset-low'], [1446.93,403.73,'inset-high']
  ]
  const ops=await liveCheck(browser,client,'tests/visual-calibration','visual calibration panel','ready',async(page,url)=>{
    await page.goto(url.href)
    await page.evaluate(()=>window.ctView.ready())
    if(client==='forever') {
      const tab=await page.evaluate(()=>window.ctView.current().scene.nodes.find(n=>n.name==='VisualCalibrationTab'))
      assert.equal(tab.size,6.4,'stock tab label uses 10 units at 0.64 UI scale')
      const order=await page.evaluate(id=>{
        const parts=window.ctView.current().scene.nodes.filter(n=>n.parent===id && n.shown && n.atlas)
        return [...document.querySelectorAll('#scene .node')].map(el=>parts.find(n=>n.id===Number(el.dataset.id))?.atlas).filter(Boolean)
      },tab.id)
      if(order.length===6) {
        assert.deepEqual(order.slice(-2),['uiframe-activetab-left','uiframe-activetab-right'])
        assert(order.indexOf('_uiframe-activetab-center')<order.indexOf('_uiframe-tab-center'))
      }
    }
    assert.deepEqual(await calibrationClicks(page,clicks),clicks.map(c=>c[2]))
  })
  assert.deepEqual(ops,[...clicks.map(()=>'click'),'resume'])
  console.log(client,'matched all',clicks.length,'native click receivers from build',client==='era'?'71313':'71542')
}

const stackingTests='tests/visual-stacking'
const stackingName='same level Raise and Lower'
const stackNames=['LayerProbeA','LayerProbeB','LayerProbeChildA','LayerProbeChildB','LayerProbeLevel','LayerProbeStrata']
async function stackState(page,top,identities,live=false) {
  const other=top==='A'?'B':'A'
  const expected=[['LayerProbe'+top,top==='A'?[255,0,0]:[0,255,0]],
    ['LayerProbeChild'+top,top==='A'?[255,255,0]:[0,0,255]],
    ['LayerProbeLevel',[255,0,255]],['LayerProbeStrata',[255,255,255]]]
  const scene=await page.evaluate(()=>window.ctView.current().scene)
  const nodes=Object.fromEntries(scene.nodes.filter(n=>stackNames.includes(n.name)).map(n=>[n.name,n]))
  assert.equal(Object.keys(nodes).length,stackNames.length)
  assert.equal(nodes['LayerProbe'+top].level,1)
  assert.equal(nodes['LayerProbe'+top].level,nodes['LayerProbe'+other].level)
  assert.equal(nodes['LayerProbeChild'+top].level,nodes['LayerProbeChild'+other].level)
  const ids=Object.fromEntries(stackNames.map(name=>[name,nodes[name].id]))
  ids.regions=scene.nodes.filter(n=>n.kind==='Texture' && Object.values(ids).includes(n.parent)).map(n=>n.id).sort((a,b)=>a-b)
  assert.equal(ids.regions.length,12)
  if (identities) assert.deepEqual(ids,identities)
  const points=expected.map(([name,color])=>{
    const n=nodes[name]
    return {id:n.id,color,x:(n.x+n.w/2)/scene.width,y:(n.y+n.h/2)/scene.height}
  })
  const pixels=await page.locator('#scene').evaluate((root,points)=>{
    const r=root.getBoundingClientRect()
    return points.map(p=>[Math.floor(r.left+p.x*r.width),Math.floor(r.top+p.y*r.height)])
  },points)
  const shot=await page.screenshot()
  const colors=await page.evaluate(async({png,pixels})=>{
    const image=new Image()
    image.src='data:image/png;base64,'+png
    await image.decode()
    const canvas=document.createElement('canvas')
    canvas.width=image.width;canvas.height=image.height
    const ctx=canvas.getContext('2d')
    ctx.drawImage(image,0,0)
    return pixels.map(([x,y])=>[...ctx.getImageData(x,y,1,1).data].slice(0,3))
  },{png:shot.toString('base64'),pixels})
  assert.deepEqual(colors,points.map(p=>p.color),'painted stack '+top)
  if (live) {
    // Click child and precedence controls before the parent click advances the stack.
    for (const p of [...points.slice(1),points[0]]) {
      const [x,y,id]=await page.locator('#scene').evaluate((root,p)=>{
        const r=root.getBoundingClientRect(),x=r.left+p.x*r.width,y=r.top+p.y*r.height
        return [x,y,Number(document.elementFromPoint(x,y)?.closest('.interactive,.hit-node')?.dataset.id)]
      },p)
      assert.equal(id,p.id,'browser pointer target')
      await page.mouse.click(x,y)
      await page.evaluate(()=>window.ctView.idle())
      assert.equal(await page.locator('#error').textContent(),'')
    }
  }
  return ids
}

async function stackingCheck(browser,client) {
  const addon='examples/HelloCT'
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'ct-stack-'))
  const page=await browser.newPage()
  try {
    const cwd=path.resolve(__dirname,'../..'),win=process.platform==='win32'
    const args=['test',addon,'--tests',stackingTests,'--name',stackingName,'--client',client,'--render',dir]
    const result=spawnSync(win?'python':'tools/ct',win?['tools/ct.py',...args]:args,{cwd,encoding:'utf8',timeout:90000})
    assert.equal(result.status,0,result.stdout+result.stderr)
    const data=JSON.parse(fs.readFileSync(path.join(dir,'scenes.json'),'utf8'))
    const {steps}=data.runs[0]
    const positions=Object.fromEntries(steps.flatMap((s,i)=>s.kind==='checkpoint'?[[s.label,i]]:[]))
    await page.setContent(htmlFor(data))
    let ids
    for (const [label,top] of [['initial','B'],['raised','A'],['lowered','B']]) {
      await page.evaluate(i=>window.ctView.show(0,i),positions[label])
      ids=await stackState(page,top,ids)
    }
    assert.equal(steps[positions.initial].scene,steps[positions.untouched].scene,'untouched scene deduplicates')
    assert.notEqual(steps[positions.initial].scene,steps[positions.raised].scene)
    assert.notEqual(steps[positions.raised].scene,steps[positions.lowered].scene)
  } finally {
    await page.close()
    fs.rmSync(dir,{recursive:true,force:true})
  }
  const ops=await liveCheck(browser,client,addon,stackingName,'initial',async(page,url)=>{
    await page.goto(url.href)
    await page.evaluate(()=>window.ctView.ready())
    let ids
    for (const top of ['B','A','B']) ids=await stackState(page,top,ids,true)
  },stackingTests)
  assert.deepEqual(ops,[...Array(12).fill('click'),'resume'])
  console.log(client,'stacking playback, live paint and pointer focus passed')
}

async function fallbackButtonCheck(browser,client) {
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'ct-fallback-'))
  const page=await browser.newPage()
  try {
    const cwd=path.resolve(__dirname,'../..'),win=process.platform==='win32'
    const args=['test','examples/HelloCT','--tests',stackingTests,'--name','fallback button artwork and label','--client',client,'--render',dir]
    const result=spawnSync(win?'python':'tools/ct',win?['tools/ct.py',...args]:args,{cwd,encoding:'utf8',timeout:90000})
    assert.equal(result.status,0,result.stdout+result.stderr)
    const rendered=JSON.parse(fs.readFileSync(path.join(dir,'scenes.json'),'utf8'))
    const run=rendered.runs[0]
    const positions=Object.fromEntries(run.steps.flatMap((s,i)=>s.kind==='checkpoint'?[[s.label,i]]:[]))
    await page.setContent(htmlFor(rendered))
    const load=async (label)=>{
      assert.notEqual(positions[label],undefined,label)
      await page.evaluate(i=>{document.body.classList.add('comparing');window.ctView.show(0,i)},positions[label])
      await page.evaluate(()=>window.ctView.ready())
    }
    // This intentionally measures the fallback browser pixels, not native artwork.
    // Hide only the text and compare its rendered crop while every other region stays put.
    const contributes=async id=>{
      const label=page.locator('#scene [data-id="'+id+'"] .label')
      const snapshot=async()=>{
        await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))))
        return (await label.screenshot({animations:'disabled'})).toString('base64')
      }
      const before=await snapshot()
      await label.evaluate(e=>e.style.opacity='0')
      const hidden=await snapshot()
      await label.evaluate(e=>e.style.removeProperty('opacity'))
      const restored=await snapshot()
      const [stable,painted]=await page.evaluate(async shots=>{
        const canvas=document.createElement('canvas'),ctx=canvas.getContext('2d',{willReadFrequently:true})
        const images=[]
        for (const shot of shots) {
          const img=new Image()
          img.src='data:image/png;base64,'+shot
          await img.decode()
          canvas.width=img.width;canvas.height=img.height
          ctx.drawImage(img,0,0)
          images.push(ctx.getImageData(0,0,img.width,img.height).data)
        }
        const [first,hidden,last]=images
        return [first.length===last.length&&first.length===hidden.length&&first.every((v,i)=>v===last[i]),first.some((v,i)=>v!==hidden[i])]
      },[before,hidden,restored])
      assert(stable,'fallback screenshots must settle')
      return painted
    }
    for (const [label,hovered] of [['fallback.idle',false],['fallback.hovered',true],['fallback.leave',false]]) {
      await load(label)
      const [button,background,highlight]=await page.evaluate(()=>{
        const nodes=window.ctView.current().scene.nodes
        return ['FallbackPaintButton','FallbackPaintBackground','FallbackPaintHighlight'].map(name=>nodes.find(n=>n.name===name))
      })
      assert.equal(button.kind,'Button','uppercase button kind must be normalized')
      assert.equal(button.text,'Fallback label')
      assert.equal(highlight.shown,hovered)
      const warnings=await page.evaluate(()=>window.ctView.diagnostics().warnings)
      assert(warnings.some(w=>w.id===background.id&&w.code==='texture'),'missing background remains unknown')
      if (hovered) assert(warnings.some(w=>w.id===highlight.id&&w.code==='texture'),'missing hover artwork remains unknown')
      else assert(await contributes(button.id),label+' fallback label must paint above background')
      const paint=(await observe(page,button.id,{checks:[{id:'paint',kind:'painted'}]}))[0]
      assert.equal(paint.status,'incomplete','unavailable native artwork cannot earn paint credit')
    }
    await load('fallback.idle')
    const idle=run.scenes[run.steps[positions['fallback.idle']].scene]
    const highlight=idle.nodes.find(n=>n.name==='FallbackPaintHighlight')
    // A mutation that paints the idle highlight over the caption must be detectable.
    highlight.shown=true
    await page.goto('about:blank')
    await page.setContent(htmlFor(rendered))
    await load('fallback.idle')
    const button=idle.nodes.find(n=>n.name==='FallbackPaintButton')
    assert.equal(await contributes(button.id),false,'opaque missing highlight hides the label')
    // A captured uppercase kind used to put the caption behind its background.
    highlight.shown=false
    button.kind='BUTTON'
    await page.goto('about:blank')
    await page.setContent(htmlFor(rendered))
    await load('fallback.idle')
    assert.equal(await contributes(button.id),false,'unnormalized button kind hides the label behind its background')
  } finally {
    await page.close()
    fs.rmSync(dir,{recursive:true,force:true})
  }
  console.log(client,'missing-art fallback label, hover visibility and obscured-label mutation passed')
}

async function editorCheck(browser) {
  const page=await browser.newPage()
  const raw='Az19+/'.repeat(12)
  const nodes=[raw,'Short',raw].map((value,i)=>({
    id:i+1,kind:'EditBox',text:value,wrap:i!==2,x:10+i*100,y:15,w:90,h:140,size:12,valign:'TOP'
  }))
  try {
    await page.setContent(htmlFor({...data,runs:[{...run,scenes:[{...scene,nodes}]}]}))
    const fields=await page.locator('#scene .field .label').evaluateAll(labels=>labels.map(el=>[
      el.textContent,el.clientHeight>12,el.scrollWidth>el.clientWidth,getComputedStyle(el).textOverflow
    ]))
    assert.deepEqual(fields,[[raw,true,false,'clip'],['Short',false,false,'clip'],[raw,false,true,'ellipsis']])
  } finally {await page.close()}
}

// Gradients, colored and repeated images, edit boxes without a template and text shadows, read from the painted pixels.
async function paintCheck(browser) {
  const blank=await browser.newPage(), page=await browser.newPage()
  try {
    // White on the left half, transparent on the right half.
    const image=await blank.evaluate(()=>{
      const c=document.createElement('canvas');c.width=c.height=8
      const g=c.getContext('2d');g.fillStyle='white';g.fillRect(0,0,4,8)
      return c.toDataURL()
    })
    // White on the upper half, transparent on the lower half.
    const rows=await blank.evaluate(()=>{
      const c=document.createElement('canvas');c.width=c.height=8
      const g=c.getContext('2d');g.fillStyle='white';g.fillRect(0,0,8,4)
      return c.toDataURL()
    })
    const box=(id,y,rest)=>({id,kind:'Texture',x:20,y,w:80,h:20,level:1,...rest})
    const colors=['VERTICAL',[0,0,1,1],[1,0,0,1]]
    const nodes=[
      box(1,10,{color:[1,1,1,1],gradient:colors}),
      box(2,40,{texture:'White',asset:'white',gradient:colors}),
      box(3,70,{texture:'White',asset:'white',uv:[0,.5,1,0],gradient:colors}),
      box(4,100,{color:[1,1,1,1],gradient:['HORIZONTAL',[1,1,1,0],[1,1,1,1]]}),
      {id:5,kind:'EditBox',plain:true,text:'a',x:120,y:10,w:80,h:20,level:1},
      {id:6,kind:'EditBox',text:'b',x:120,y:40,w:80,h:20,level:1},
      {...text,id:7,y:70,shadow:[2,3,1,0,0,.5]}, {...text,id:8,y:100,shadow:false}, {...text,id:9,y:130},
      // One image in two colors, a turned border strip that repeats along the top, and one that repeats down the side.
      box(10,10,{x:220,texture:'White',asset:'white',color:[0,.5,1,1]}),
      box(11,40,{x:220,texture:'White',asset:'white',color:[1,.8,0,1],alpha:.5}),
      box(12,70,{x:220,texture:'White',asset:'white',color:[1,0,0,1],uv:[0,0,3,3],uv8:[0,3,1,3,0,0,1,0]}),
      box(13,100,{x:220,h:60,texture:'Rows',asset:'rows',uv:[0,1,0,3],uv8:[0,0,0,3,1,0,1,3]}),
      // A gradient over three copies side by side, and over a turned strip.
      box(14,130,{texture:'Rows',asset:'rows',uv:[0,3,0,1],uv8:[0,0,0,1,3,0,3,1],gradient:['HORIZONTAL',[1,0,0,1],[0,0,1,1]]}),
      box(15,155,{texture:'White',asset:'white',uv:[0,0,3,3],uv8:[0,3,1,3,0,0,1,0],gradient:['HORIZONTAL',[1,0,0,1],[0,0,1,1]]})
    ]
    await page.setContent(htmlFor({...data,assets:{white:image,rows},runs:[{...run,scenes:[{...scene,nodes}]}]}))
    await page.evaluate(()=>{document.body.classList.add('comparing');document.querySelector('#scene').style.background='black'})
    const shot='data:image/png;base64,'+(await page.locator('#scene').screenshot()).toString('base64')
    const sample=(url,points)=>blank.evaluate(async([url,points])=>{
      const img=new Image();img.src=url;await img.decode()
      const c=document.createElement('canvas');c.width=img.width;c.height=img.height
      const g=c.getContext('2d');g.drawImage(img,0,0)
      return points.map(([x,y])=>[...g.getImageData(x,y,1,1).data].slice(0,3))
    },[url,points])
    let pixels=await sample(shot,[[40,11],[40,28],[40,41],[40,58],[80,50],[40,71],[80,88],[22,110],[97,110],[190,20]])
    const near=(i,want)=>assert(pixels[i].every((v,n)=>Math.abs(v-want[n])<=25),'pixel '+i+': '+pixels[i]+', expected '+want)
    near(0,[255,0,0]); near(1,[0,0,255]) // the second color is at the top
    near(2,[255,0,0]); near(3,[0,0,255]) // the same on an image
    near(4,[0,0,0]) // nothing where the image is transparent
    near(5,[255,0,0]); near(6,[0,0,255]) // a flipped image keeps the direction
    near(7,[0,0,0]); near(8,[255,255,255])
    near(9,[0,0,0]) // no box behind an edit box without a template
    pixels=await sample(shot,[[230,20],[290,20],[230,50],[222,73],[298,73],[260,87],[260,105],[260,115],[260,125],[260,145],[260,155]])
    near(0,[0,128,255]); near(1,[0,0,0]) // the color multiplies the image, and nothing shows where the image is transparent
    near(2,[128,102,0]) // the same image in another color, half transparent
    near(3,[255,0,0]); near(4,[255,0,0]); near(5,[0,0,0]) // the whole top strip, white side up
    for (const i of [6,8,9]) near(i,[255,255,255])
    near(7,[0,0,0]); near(10,[0,0,0]) // three copies down the side
    pixels=await sample(shot,[[22,133],[60,133],[97,133],[60,147],[22,158],[97,158],[60,172]])
    near(0,[250,0,5]); near(1,[128,0,128]); near(2,[9,0,246]); near(3,[0,0,0]) // one gradient across all copies
    near(4,[250,0,5]); near(5,[9,0,246]); near(6,[0,0,0])
    pixels=await sample(await page.evaluate(()=>window.ctView.png()),[[230,20],[222,73],[298,73],[260,105],[260,145]])
    near(0,[0,128,255]); near(1,[255,0,0]); near(2,[255,0,0]); near(3,[255,255,255]); near(4,[255,255,255]) // Save PNG
    const styles=await page.locator('#scene .node').evaluateAll(els=>Object.fromEntries(els.map(el=>
      [el.dataset.id,[el.classList.contains('field'),getComputedStyle(el).textShadow]])))
    assert.equal(styles[5][0],false)
    assert.equal(styles[6][0],true)
    assert.match(styles[7][1],/rgba\(255, 0, 0, 0\.5\) 2px 3px 0px/)
    assert.equal(styles[8][1],'none')
    assert.match(styles[9][1],/1px 1px 1px/) // a recording without the key keeps the usual shadow
  } finally {await blank.close();await page.close()}
  console.log('gradients, image colors, turned and repeated images, plain edit boxes and text shadows passed')
}

async function main() {
  const browser=await chromium.launch()
  try {
    const clients = process.argv[2]==='--client' ? [process.argv[3]] : ['era','forever']
    if (process.argv.includes('--stacking-only')) {
      for (const client of clients) await stackingCheck(browser,client)
      return
    }
    if (process.argv.includes('--fallback-only')) {
      for (const client of clients) await fallbackButtonCheck(browser,client)
      return
    }
    await editorCheck(browser)
    if (process.argv.includes('--editor-only')) return
    await paintCheck(browser)
    if (process.argv.includes('--paint-only')) return
    const page=await browser.newPage()
    const errors=[]
    page.on('pageerror',e=>errors.push(e.message))
    await page.setContent(htmlFor({...data,live:true}))
    await page.evaluate(()=>{
      window.sent=[]
      window.ctSend=async e=>{window.sent.push(e);return e.op==='resume'?{done:true}:JSON.parse(document.querySelector('#data').textContent)}
    })
    const go=page.getByRole('button',{name:'Go',exact:true})
    await go.click({timeout:3000})
    await page.evaluate(()=>window.ctView.idle())
    const actions=await page.evaluate(()=>window.sent)
    assert(actions.some(e=>e.op==='click' && e.id===1 && e.x>20 && e.x<100))
    assert.match(await page.evaluate(()=>window.ctView.png()),/^data:image\/png;base64,/)
    assert.equal(await page.locator('#scene .label span').textContent(),'Ready')
    await page.locator('#resume').click()
    await page.evaluate(()=>window.ctView.idle())
    assert.equal(await page.locator('#mode').textContent(),'Resumed')
    assert.deepEqual(errors,[])
    for (const client of clients) {
      assert(['era','forever'].includes(client))
      await stackingCheck(browser,client)
      await fallbackButtonCheck(browser,client)
      await calibrationCheck(browser,client)
      await rowCheck(browser,client)
    }
  } finally {await browser.close()}
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'ct-viewer-'))
  function compare(action,expected) {
    fs.writeFileSync(path.join(dir,'index.html'),htmlFor(data))
    const result=spawnSync(process.execPath,[require.resolve('../visual/compare.cjs'),action,dir],{encoding:'utf8'})
    assert.equal(result.status,expected,result.stdout+result.stderr)
    const report=path.join(dir,'visual-results')
    assert.match(fs.readFileSync(path.join(report,'junit.xml'),'utf8'),/&lt;fixture&gt;/)
    return JSON.parse(fs.readFileSync(path.join(report,'results.json'),'utf8')).cases[0]
  }
  try {
    assert.equal(compare('test',1).errors[0].code,'unapproved')
    assert.equal(compare('approve',0).status,'approved')
    assert.equal(compare('test',0).status,'passed')
    scene.nodes.push({...button,id:3,x:35}, {...text,id:4,w:6,fontEstimate:{size:12,lineHeight:11}},
      {...text,id:5,clip:[110,30,16,24]}, {...text,id:6,x:275},
      {id:7,kind:'Texture',texture:'Missing',x:35,y:80,w:18,h:18})
    button.alpha=.3
    button.enabled=false
    const bad=compare('test',1)
    for(const code of ['overlap','overflow','clipped','offscreen','state','pixels'])
      assert(bad.errors.some(e=>e.code===code),code)
    assert.deepEqual(bad.estimatedFontIds,[4])
    assert(bad.warnings.some(e=>e.code==='texture'))
    assert(fs.existsSync(path.join(dir,'visual-results',bad.diff)))
    scene.nodes.splice(2)
    button.alpha=1
    button.enabled=true
    button.approx='Unverified sizing'
    assert.equal(compare('approve',3).status,'incomplete')
    assert.equal(compare('test',3).status,'incomplete')
    assert.match(fs.readFileSync(path.join(dir,'visual-results','junit.xml'),'utf8'),/<failure/)
    delete button.approx
    assert.equal(compare('test',0).status,'passed')
    const extra={...run,name:'extra',scenes:[{...scene,nodes:[{...button,approx:'unknown'}]}]}
    data.runs.push(extra)
    compare('approve',3)
    data.runs.pop()
    assert.equal(compare('test',0).status,'passed')
    data.complete=false
    fs.writeFileSync(path.join(dir,'index.html'),htmlFor(data))
    assert.equal(spawnSync(process.execPath,[require.resolve('../visual/compare.cjs'),'test',dir]).status,2)
    data.complete=true
    fs.writeFileSync(path.join(dir,'index.html'),htmlFor(data))
    const invalid=spawnSync(process.execPath,[require.resolve('../visual/compare.cjs'),'approve',dir,'--baselines',dir],{encoding:'utf8'})
    assert.equal(invalid.status,2)
    console.log('Viewer, live input, PNG, approval and seeded defects passed')
  } finally {fs.rmSync(dir,{recursive:true,force:true});fs.rmSync(dir+'.baselines',{recursive:true,force:true})}
}
module.exports={liveCheck,calibrationClicks}
if (require.main===module) main().catch(e=>{console.error(e);process.exitCode=1})

// Optional Playwright command. Run trusted viewer code against inert exported data.
// Keep approval separate from testing. Images and reports can contain local artwork.
'use strict'
const fs=require('node:fs')
const path=require('node:path')
const {parseArgs}=require('node:util')
const {createHash,randomUUID}=require('node:crypto')
const hash=value=>createHash('sha256').update(JSON.stringify(value)).digest('hex')
const xml=s=>String(s).replace(/&/g,'&amp;').replace(/"/g,'&quot;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g,'')
function write(file,data) {
  const tmp=file+'.'+randomUUID()+'.tmp'
  fs.writeFileSync(tmp,data,{mode:0o600,flag:'wx'})
  try { fs.renameSync(tmp,file) }
  catch (e) {
    try { fs.unlinkSync(tmp) } catch {}
    throw e
  }
}
function folder(dir) {
  fs.mkdirSync(dir,{recursive:true,mode:0o700})
  return dir
}
function readCapture(dir) {
  const html=fs.readFileSync(path.join(dir,'index.html'),'utf8')
  const match=html.match(/<script type="application\/json" id="data">([\s\S]*?)<\/script>/)
  if (!match) throw Error('No CheckThat capture in index.html')
  const data=JSON.parse(match[1])
  if (data.format!==1 || data.live || !Array.isArray(data.runs)) throw Error('Expected static format 1')
  if (data.complete!==true) throw Error('Capture is incomplete. Rerun the Lua tests.')
  return data
}
function htmlFor(data) {
  return fs.readFileSync(path.join(__dirname,'viewer.html'),'utf8')
    .replace('__CT_DATA__',()=>JSON.stringify(data).replace(/</g,'\\u003c'))
}
// Compare decoded pixels in the same Chromium process. No native image library required.
async function difference([a,b]) {
  const images=await Promise.all([a,b].map(async src=>{
    const img=new Image()
    img.src='data:image/png;base64,'+src
    await img.decode()
    return img
  }))
  const canvas=document.createElement('canvas')
  canvas.width=Math.max(...images.map(img=>img.width))
  canvas.height=Math.max(...images.map(img=>img.height))
  const ctx=canvas.getContext('2d',{willReadFrequently:true})
  const [left,right]=images.map(img=>{
    ctx.clearRect(0,0,canvas.width,canvas.height)
    ctx.drawImage(img,0,0)
    return ctx.getImageData(0,0,canvas.width,canvas.height).data
  })
  const output=ctx.createImageData(canvas.width,canvas.height)
  let count=0
  for (let i=0;i<left.length;i+=4) {
    if (left[i]!==right[i] || left[i+1]!==right[i+1] || left[i+2]!==right[i+2] || left[i+3]!==right[i+3]) {
      count++
      output.data.set([255,38,95,255],i)
    } else output.data.set([right[i],right[i+1],right[i+2],55],i)
  }
  ctx.putImageData(output,0,0)
  return {count,png:canvas.toDataURL().split(',')[1]}
}
function report(output,environment,cases) {
  const failures=cases.filter(c=>c.errors.length).length
  const incomplete=cases.filter(c=>c.status==='incomplete').length
  const result={format:1,complete:true,environment,failures,incomplete,cases}
  const tests=cases.map(c=>{
    const detail=xml(c.errors.concat(c.warnings).map(e=>e.code+' '+e.detail).join('\n'))
    const verdict=c.errors.length?'<failure>'+detail+'</failure>':c.warnings.length?'<failure type="incomplete">'+detail+'</failure>':''
    return '<testcase classname="'+xml(c.client)+'" name="'+xml(c.name+' · '+c.scene+' · '+c.label)+'">'+verdict+'</testcase>'
  })
  write(path.join(output,'junit.xml'),'<testsuite name="CheckThat browser" tests="'+cases.length+'" failures="'+(failures+incomplete)+'" skipped="0">\n'+tests.join('\n')+'\n</testsuite>\n')
  write(path.join(output,'results.json'),JSON.stringify(result,null,2))
  if (failures || incomplete) process.exitCode=failures ? 1 : 3
  return cases.length+' scenes · '+failures+' failed · '+incomplete+' incomplete · '+output
}
function invalidate(output) {
  const files={
    'results.json':JSON.stringify({format:1,complete:false}),
    'junit.xml':'<testsuite tests="1" failures="1"><testcase name="verification"><failure>Incomplete run</failure></testcase></testsuite>'
  }
  let error
  for (const [name,data] of Object.entries(files)) {
    const file=path.join(output,name)
    try { write(file,data) }
    catch (e) {
      error ||= e
      try { fs.unlinkSync(file) } catch {}
    }
  }
  if (error) throw error
}
async function check(page,run,index,output,approved,approve,env) {
  const {client,build,file,name,scenes,steps}=run
  const key=hash([client,build,file,name]).slice(0,24)
  const previous=approved[key]
  const cases=[], snapshots=[], images=[]
  for (const [i,scene] of scenes.entries()) {
    const position=steps.findIndex(step=>step.scene===i)
    if (position<0) throw Error('Unreferenced capture scene')
    const {width,height}=scene
    if (![width,height].every(n=>Number.isInteger(n)&&n>0&&n<=8192) || width*height>33554432)
      throw Error('Invalid capture viewport')
    await page.setViewportSize({width,height})
    await page.evaluate(([run,step])=>window.ctView.show(run,step),[index,position])
    const rendered=await page.evaluate(()=>{
      const root=document.querySelector('#scene')
      const controls=[...root.querySelectorAll('[role]')].map(e=>[e.dataset.id,e.getAttribute('role'),e.getAttribute('aria-label'),e.getAttribute('aria-disabled'),e.getAttribute('aria-checked')])
      return {...window.ctView.diagnostics(),controls}
    })
    const {errors,warnings,controls}=rendered
    const snapshot={width,height,controls,labels:steps.filter(s=>s.scene===i).map(s=>s.label)}
    const prefix=key+'-'+i+'.'
    const actual=await page.locator('#scene').screenshot({animations:'disabled',timeout:10000})
    const c={client,build,name,scene:i,label:steps[position].label,actual:prefix+'actual.png',errors,warnings}
    const estimates=scene.nodes.filter(n=>n.fontEstimate && n.shown!==false).map(n=>n.id)
    if (estimates.length) c.estimatedFontIds=estimates
    write(path.join(output,c.actual),actual)
    snapshots.push(snapshot)
    images.push(actual)
    const fail=(code,detail)=>errors.push({code,detail})
    const image=previous?.images?.[i]
    if (!approve) {
      if (!previous || !previous.scenes[i] || !image) fail('unapproved','No approved screenshot')
      else {
        if (hash(previous.environment)!==hash(env)) fail('environment','Browser or asset configuration changed')
        if (hash(previous.scenes[i])!==hash(snapshot)) fail('state','Viewport, checkpoint or control state changed')
        const expected=Buffer.from(image,'base64')
        if (!actual.equals(expected)) {
          const diff=await page.evaluate(difference,[expected.toString('base64'),actual.toString('base64')])
          if (diff.count) {
            fail('pixels',diff.count+' pixels changed')
            c.expected=prefix+'expected.png'
            c.diff=prefix+'diff.png'
            write(path.join(output,c.expected),expected)
            write(path.join(output,c.diff),Buffer.from(diff.png,'base64'))
          }
        }
      }
    }
    cases.push(c)
  }
  if (!cases.length) throw Error('No scenes for '+name)
  if (previous && previous.scenes.length!==scenes.length)
    cases[0].errors.push({code:'sequence',detail:'Scene count changed'})
  const failed=cases.some(c=>c.errors.length)
  if (approve) approved[key]={environment:env,scenes:snapshots,images:images.map(img=>img.toString('base64'))}
  for (const c of cases) {
    c.status=c.errors.length?'failed':c.warnings.length?'incomplete':approve?(failed?'not approved':'approved'):'passed'
    if (c.errors.length) console.error(c.client,c.name,c.label,c.errors.slice(0,3).map(e=>e.detail).join(', '))
  }
  return cases
}
async function main() {
  const {positionals:[action,dir],values}=parseArgs({allowPositionals:true,options:{baselines:{type:'string'},name:{type:'string'}}})
  if (!['test','approve'].includes(action)||!dir) throw Error('Expected test or approve and a capture directory')
  const capture=fs.realpathSync.native(dir)
  const base=path.resolve(values.baselines||capture+'.baselines')
  const output=path.join(capture,'visual-results')
  for (const file of [base,output,path.join(capture,'index.html')]) {
    if (fs.lstatSync(file,{throwIfNoEntry:false})?.isSymbolicLink()) throw Error('Refusing a symbolic link')
  }
  const resolved=fs.existsSync(base) ? fs.realpathSync.native(base) : path.join(fs.realpathSync.native(path.dirname(base)),path.basename(base))
  const contains=(a,b)=>{
    const relative=path.relative(a,b)
    return relative==='' || (relative!=='..' && !relative.startsWith('..'+path.sep) && !path.isAbsolute(relative))
  }
  if (contains(capture,resolved)||contains(resolved,capture)) throw Error('Keep approved references separate from the capture')
  const catalog=path.join(resolved,'approved-'+hash(values.name||null).slice(0,24)+'.json')
  if (fs.lstatSync(catalog,{throwIfNoEntry:false})?.isSymbolicLink()) throw Error('Refusing a linked catalog')
  folder(output)
  invalidate(output)
  const data=readCapture(capture)
  data.runs=data.runs.filter(r=>!values.name||r.name.includes(values.name))
  if (!data.runs.length) throw Error('No matching run')
  let chromium
  try { ({chromium}=require('playwright')) }
  catch { throw Error('Install Playwright and Chromium for optional visual tests') }
  const approved=action==='test' && fs.existsSync(catalog) ? JSON.parse(fs.readFileSync(catalog,'utf8')) : {}
  const keys=data.runs.map(r=>hash([r.client,r.build,r.file,r.name]).slice(0,24))
  if (keys.length!==new Set(keys).size) throw Error('Duplicate run identity')
  const browser=await chromium.launch({headless:true})
  const results=[]
  const errors=[]
  let env
  try {
    const page=await browser.newPage({deviceScaleFactor:1,locale:'en-US',timezoneId:'UTC'})
    env={chromium:browser.version(),platform:process.platform,arch:process.arch,dpr:1,locale:'en-US',viewer:hash(htmlFor({}))}
    page.on('pageerror',e=>errors.push(e.message))
    await page.route('**/*',route=>route.abort())
    await page.setContent(htmlFor(data))
    await page.evaluate(()=>document.body.classList.add('comparing'))
    for (const [index,run] of data.runs.entries()) {
      const keys=new Set(run.scenes.flatMap(s=>s.nodes.flatMap(n=>[n.asset,n.fontAsset]).filter(Boolean)))
      const assets=hash([...keys].sort().map(k=>[k,data.assets?.[k]]))
      results.push(...await check(page,run,index,output,approved,action==='approve',{...env,assets}))
    }
    if (action==='test' && Object.keys(approved).some(k=>!keys.includes(k))) {
      results[0].errors.push({code:'inventory',detail:'An approved test or client is missing'})
      results[0].status='failed'
    }
  } finally { await browser.close() }
  if (errors.length) throw Error(errors.join('\n'))
  const approve=action==='approve' && results.every(c=>c.status==='approved')
  if (action==='approve' && !approve) {
    for (const c of results) if (c.status==='approved') c.status='not approved'
  }
  // Publish the reports first, then commit the approved reference as the final write.
  let summary
  try {
    summary=report(output,env,results)
    if (approve) {
      folder(resolved)
      write(catalog,JSON.stringify(approved))
    }
  } catch (e) {
    invalidate(output)
    throw e
  }
  console.log(summary)
}
if (require.main===module) main().catch(e=>{console.error(e.message);process.exitCode=2})
module.exports={htmlFor}

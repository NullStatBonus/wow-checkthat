'use strict'

// Measure the rendered checkpoint. Scene metadata supplies identities and known limitations.
async function observe(page, targetId, visual) {
  await page.evaluate(async () => {
    await window.ctView.ready()
    await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))
  })
  const measurement = await page.evaluate(({targetId, visual}) => {
    const {scene} = window.ctView.current()
    const root = document.querySelector('#scene')
    const nodes = scene.nodes.filter(n => String(n.id) === String(targetId))
    const result = (status, detail) => ({error:{status,detail}})
    if (nodes.length !== 1) return result('incomplete','Bound frame identity is missing or ambiguous')
    const frame = nodes[0]
    const children = scene.nodes.filter(n => n.parent === frame.id && n.kind === 'FontString' && n.text != null)
    if (visual.subject === 'uniqueTextChild' && children.length !== 1)
      return result('incomplete','Bound frame requires exactly one text child')
    const subject = visual.subject === 'uniqueTextChild' ? children[0] : frame
    const find = id => [...root.querySelectorAll('.node')].filter(e => e.dataset.id === String(id))
    const frames = find(frame.id), subjects = find(subject.id)
    if (frames.length !== 1 || subjects.length !== 1)
      return result(subjects.length > 1 || frames.length > 1 || subject.shown !== false && subject.alpha !== 0 ? 'incomplete':'fail','Frame or subject has no unique visible DOM node')
    const el = subjects[0], owner = frames[0], label = el.querySelector('.label')
    const rect = e => e.getBoundingClientRect()
    const box = rect(el), bounds = rect(owner), screen = rect(root)
    const width = screen.width / scene.width, height = screen.height / scene.height
    const visible = e => {
      for (let p = e; p; p = p.parentElement) {
        const s = getComputedStyle(p)
        if (s.visibility !== 'visible' || s.display === 'none' || +s.opacity === 0) return false
      }
      return true
    }
    const ranges = []
    if (label) {
      const walker = document.createTreeWalker(label, NodeFilter.SHOW_TEXT)
      for (let text; (text = walker.nextNode());) {
        const range = document.createRange()
        range.selectNodeContents(text)
        ranges.push(...range.getClientRects())
      }
    }
    const content = ranges.length ? ranges : [box]
    // A fractional shortage can trigger an ellipsis even when scrollWidth equals clientWidth.
    const fitsX = (a,b) => a.left >= b.left-.001*width && a.right <= b.right+.001*width
    const contained = (a,b) => fitsX(a,b) && a.top >= b.top-.5 && a.bottom <= b.bottom+.5
    const onScreen = content.every(r => contained(r,screen) &&
      contained(r,{left:0,top:0,right:innerWidth,bottom:innerHeight}))
    const inside = onScreen && content.every(r => contained(r,box) && contained(r,bounds))
    let clipping = false, unknownClip = false
    for (let p = label || el; p; p = p.parentElement) {
      const s = getComputedStyle(p)
      const r = rect(p)
      if (s.overflowX !== 'visible' && content.some(a => !fitsX(a,r)) ||
          s.overflowY !== 'visible' && content.some(a => a.top < r.top-(p===label ? height : .5) || a.bottom > r.bottom+(p===label ? height : .5))) clipping = true
      if (s.clipPath !== 'none') {
        const inset = /^inset\(([-.\d]+)px(?: ([-.\d]+)px)?(?: ([-.\d]+)px)?(?: ([-.\d]+)px)?\)$/.exec(s.clipPath)
        if (!inset) unknownClip = true
        else {
          const [,t,right=t,bottom=t,left=right] = inset
          const clip = {left:r.left+left*width,top:r.top+t*height,right:r.right-right*width,bottom:r.bottom-bottom*height}
          if (content.some(a => !contained(a,clip))) clipping = true
        }
      }
    }
    const scroll = [label,el].filter(Boolean).some(e => e.scrollWidth > e.clientWidth+1 || e.scrollHeight > e.clientHeight+1)
    const x = (box.left+box.right)/2, y=(box.top+box.bottom)/2
    const hit = document.elementFromPoint(x,y)?.closest('.interactive,.hit-node')
    const center = {x:(Math.min(...content.map(r=>r.left))+Math.max(...content.map(r=>r.right)))/2,
      y:(Math.min(...content.map(r=>r.top))+Math.max(...content.map(r=>r.bottom)))/2}
    const warnings = window.ctView.diagnostics().warnings
    const dependencies = new Set([frame.id,subject.id])
    const uncertain = warnings.filter(w => dependencies.has(w.id) && w.code !== 'partial').map(w=>w.detail)
    // An unknown texture overlapping the subject can change paint or hit observations.
    const overlaps = (a,b) => a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top
    const nearby = warnings.filter(w => !dependencies.has(w.id) && find(w.id).some(e => overlaps(rect(e),box)))
    return {subject:subject.id, estimatedFont:!!subject.fontEstimate, text:label && visible(label) ? label.innerText : null, label:!!label, visible:visible(el)&&visible(owner),
      fits:inside&&!clipping&&!scroll&&box.width>0&&box.height>0, clipped:clipping||!onScreen, unknownClip,
      distance:Math.max(Math.abs(center.x-(bounds.left+bounds.right)/2)/width,Math.abs(center.y-(bounds.top+bounds.bottom)/2)/height),
      hit:hit?.dataset.id===el.dataset.id && el.getAttribute('aria-disabled') !== 'true', point:{x,y}, uncertain, nearby:nearby.map(w=>w.detail)}
  }, {targetId,visual})
  if (measurement.error) return visual.checks.map(c=>({id:c.id,...measurement.error}))
  const m = measurement
  let paint
  if (visual.checks.some(c=>c.kind==='painted') && m.visible && !m.uncertain.length && !m.nearby.length && !m.unknownClip) {
    const snapshot = async () => {
      await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))))
      return (await page.screenshot({animations:'disabled'})).toString('base64')
    }
    const compare = async (shots) => page.evaluate(async shots=>{
      const canvas=document.createElement('canvas'), context=canvas.getContext('2d',{willReadFrequently:true})
      async function pixels(src) {
        const img=new Image()
        img.src='data:image/png;base64,'+src
        await img.decode()
        canvas.width=img.width
        canvas.height=img.height
        context.drawImage(img,0,0)
        return context.getImageData(0,0,img.width,img.height).data
      }
      const images=[]
      for (const shot of shots) images.push(await pixels(shot))
      const [a,b,restored,clear,clearHidden]=images
      let painted=false, obscured=false, stable=true
      for(let i=0;i<a.length;i+=4) {
        const changed=(first,second)=>[0,1,2,3].some(ch=>first[i+ch]!==second[i+ch])
        const contribution=changed(a,b)
        if (changed(a,restored)) stable=false
        if (contribution) painted=true
        if (clear && changed(clear,clearHidden) && !contribution) obscured=true
      }
      return stable ? painted && !obscured : null
    },shots)
    const before = await snapshot()
    const selector='#scene .node[data-id='+JSON.stringify(String(m.subject))+']'
    const locator = page.locator(selector+(m.label?' .label':''))
    const readStyle = e=>({value:e.style.getPropertyValue('opacity'),priority:e.style.getPropertyPriority('opacity')})
    const css = await locator.evaluate(readStyle)
    const overlays=await page.locator(selector).evaluate(e=>{
      const z=n=>Number(getComputedStyle(n).zIndex)||0
      const r=e.getBoundingClientRect()
      return [...e.parentElement.children].filter(n=>n!==e && (z(n)>z(e) || z(n)===z(e) && !!(e.compareDocumentPosition(n)&Node.DOCUMENT_POSITION_FOLLOWING)))
        .filter(n=>{
          const b=n.getBoundingClientRect()
          return r.left<b.right&&r.right>b.left&&r.top<b.bottom&&r.bottom>b.top
        }).map(n=>({index:[...e.parentElement.children].indexOf(n),value:n.style.getPropertyValue('opacity'),priority:n.style.getPropertyPriority('opacity')}))
    })
    async function hideSubject(hidden) {
      await locator.evaluate((e,s)=>e.style.setProperty('opacity',s.value,s.priority),hidden?{value:'0',priority:'important'}:css)
    }
    async function hideOverlays(hidden) {
      await page.evaluate(({overlays,hidden})=>{
        const children=document.querySelector('#scene').children
        for (const overlay of overlays)
          children[overlay.index].style.setProperty('opacity',hidden?'0':overlay.value,hidden?'important':overlay.priority)
      },{overlays,hidden})
    }
    let hidden, clear, clearHidden
    try {
      await hideSubject(true)
      hidden=await snapshot()
      if (overlays.length) {
        await hideOverlays(true)
        clearHidden=await snapshot()
        await hideSubject(false)
        clear=await snapshot()
      }
    } finally {
      await hideSubject(false)
      await hideOverlays(false)
    }
    const restored=await snapshot()
    paint=await compare(clear?[before,hidden,restored,clear,clearHidden]:[before,hidden,restored])
  }
  return visual.checks.map(c=>{
    const verdict = (status,detail,extra) => ({id:c.id,status,
      detail:m.estimatedFont ? detail+' (estimated font metrics)' : detail,...extra})
    const check=(ok,yes,no,extra)=>verdict(ok?'pass':'fail',ok?yes:no,ok?extra:undefined)
    if (!m.visible) return verdict('fail','Subject is not visible in the browser')
    if (m.uncertain.length) return verdict('incomplete',m.uncertain.join('; '))
    if (m.unknownClip) return verdict('incomplete','Unsupported CSS clip path')
    switch (c.kind) {
      case 'text':
        if (m.clipped) return verdict('fail','Displayed text is clipped')
        return check(m.label && m.text === c.equals,'Rendered text matches','Expected '+JSON.stringify(c.equals)+', saw '+JSON.stringify(m.text))
      case 'fits': return check(m.fits,'Subject content fits without clipping or scroll overflow','Subject content overflows or is clipped')
      case 'centered': return check(m.label && m.fits && m.distance <= c.withinPixels+.01,'Content centered within '+c.withinPixels+' pixels','Content center differs by '+m.distance.toFixed(2)+' pixels or is clipped')
      case 'receivesPointer': return check(m.hit,'Browser hits bound subject at center','Browser center hits another element or disabled control',{point:m.point})
      case 'painted':
        if (m.nearby.length) return verdict('incomplete',m.nearby.join('; '))
        if (paint == null) return verdict('incomplete','Browser paint did not settle')
        return check(paint,'Subject contributes unobscured browser pixels','Subject paint is absent or obscured')
      default: return verdict('incomplete','Unsupported browser observation')
    }
  })
}
module.exports={observe}

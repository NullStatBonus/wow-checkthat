// End-to-end control for the calibration tool. No real screenshots or game data.
'use strict'
const assert=require('node:assert/strict')
const fs=require('node:fs'), os=require('node:os'), path=require('node:path')
const {pathToFileURL}=require('node:url')
const {spawnSync}=require('node:child_process')
const {chromium}=require('playwright')
const {extractPanel}=require('./panel.cjs')
const client=process.argv[2]
assert(['era','forever'].includes(client))
const info=require('../clients/'+client+'.json')
const scale=768/1080
const version=info.build.slice(0,info.build.lastIndexOf('.')), build=info.build.slice(version.length+1)
const clicks=[['plain',386,56],['level-high',386,100],['passive-low',386,144],
  ['passive-low',385,144],['alpha-high',386,188],['inset-low',290,232],['inset-high',386,232]]
const saved=`VisualCalibrationDB = {format=1, version="${version}", build="${build}", interface=${info.interface},
  scale=${scale}, physical={1920,1080}, viewport={1920,1080}, locale="enUS", panel={rect={700,339,520,402}},
  clip={width=123.33}, tab={unavailable=true},
  clicks={${clicks.map(([id,x,y])=>`{id="${id}",button="LeftButton",cursor={${(700+x)*scale},${(741-y)*scale}}}`).join(',')}} }`
async function main() {
  const browser=await chromium.launch()
  const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'ct-calibration-'))
  const file=name=>path.join(tmp,name)
  try {
    fs.writeFileSync(file('fixture.lua'),saved)
    const page=await browser.newPage({viewport:{width:560,height:440}})
    for(const phase of ['before','after']) {
      await page.setContent('<div style="background:black;color:white;width:520px;height:402px;display:grid;place-items:center">'+phase+'</div>')
      await page.screenshot({path:file(phase+'.png')})
    }
    await assert.rejects(extractPanel(page,file('before.png'),421,402),/missing or wrong size/)
    const result=spawnSync(process.platform==='win32'?'python':'.venv/bin/python',
      ['tools/visual-tests/calibrate.py','--client',client,'--saved',file('fixture.lua'),'--before',file('before.png'),
       '--after',file('after.png'),'--out',file('comparison')],{encoding:'utf8',timeout:90000})
    assert.equal(result.status,0,result.stderr+result.stdout)
    await page.goto(pathToFileURL(file('comparison/compare.html')).href)
    await page.evaluate(()=>Promise.all([...document.images].map(i=>i.decode())))
    assert.match(await page.locator('#click-summary').innerText(),/7 of 7 matched/)
    assert.match(await page.locator('#measurement-summary').innerText(),/physical px/)
    assert.deepEqual(await page.locator('.side img').evaluateAll(images=>images.map(i=>[i.naturalWidth,i.naturalHeight])),
      Array(4).fill([520,402]))
    for(const phase of ['before','after']) {
      await page.locator('#phase-'+phase).check({timeout:1500})
      const card=page.locator('.pair:visible')
      assert.equal(await card.count(),1)
      assert.equal((await card.locator('h3').textContent()).toLowerCase(),phase+' clicks')
      await card.locator('.overlay-toggle').click()
      const range=card.locator('.comparison-range')
      await range.press('End')
      assert.equal(await range.inputValue(),'100')
    }
    console.log(client,'synthetic calibration, isolated PNG panels, repeated input, replay and overlays passed')
  } finally {
    await browser.close()
    fs.rmSync(tmp,{recursive:true,force:true})
  }
}
main().catch(error=>{console.error(error);process.exitCode=1})

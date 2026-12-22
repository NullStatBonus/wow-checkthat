// Exercise the generated, self-contained window report as a local file.
'use strict'
const assert = require('node:assert/strict')
const fs = require('node:fs/promises')
const path = require('node:path')
const {pathToFileURL} = require('node:url')
const {chromium} = require('playwright')

async function main() {
  const browser = await chromium.launch({headless:true})
  try {
    const page = await browser.newPage({acceptDownloads:true, viewport:{width:1440,height:900}})
    const errors = [], external = []
    page.on('pageerror', error => errors.push(error.message))
    page.on('console', message => {if (message.type() === 'error') errors.push(message.text())})
    await page.route(/^https?:\/\//, route => {
      external.push(route.request().url())
      return route.abort()
    })
    const file = pathToFileURL(path.resolve(__dirname, '../../docs/stock-windows.html')).href
    await page.goto(file)
    const records = JSON.parse(await page.locator('#records').textContent())
    assert.ok(records.length > 30)
    assert.deepEqual([...new Set(records.map(row=>row.client))].sort(), ['era','forever'])
    const query = page.getByRole('searchbox', {name:'Find a window or control'})
    const client = page.getByRole('combobox', {name:'Client'})
    const evidence = page.getByRole('combobox', {name:'Evidence'})
    const family = page.getByRole('combobox', {name:'Family'})
    const source = page.getByRole('combobox', {name:'Source path'})
    const count = page.getByRole('status')
    const rows = page.getByRole('region', {name:'Window results'}).locator('.row')
    const next = page.getByRole('button', {name:'Next'})
    const prev = page.getByRole('button', {name:'Previous'})
    const reset = page.getByRole('button', {name:'Reset'})
    const names = {era:'Classic Era', forever:'Forever'}

    function matches(text, selected={}) {
      const terms = text.toLowerCase().trim().split(/\s+/)
      return records.filter(row=>Object.entries(selected).every(([key,value])=>row[key]===value)
        && terms.every(term=>JSON.stringify(row).toLowerCase().includes(term)))
    }
    async function checkPage(expected, offset=0) {
      const n=expected.length
      assert.equal(await count.textContent(), n
        ? `${offset+1}–${Math.min(n,offset+30)} of ${n} entries`
        : 'No matches. Try a frame name or reset the filters.')
      assert.equal(await rows.count(), Math.min(30,n-offset))
      assert.equal(await prev.isDisabled(), offset===0)
      assert.equal(await next.isDisabled(), offset+30>=n)
      const keys = await rows.evaluateAll(nodes=>nodes.map(row=>[
        row.querySelector('.key').textContent.split(' · ')[0],
        row.querySelector('strong').textContent,
      ]))
      const valid = new Set(expected.map(row=>JSON.stringify([names[row.client],row.name])))
      assert.equal(new Set(keys.map(key=>JSON.stringify(key))).size, keys.length)
      assert.ok(keys.every(key=>valid.has(JSON.stringify(key))), 'results match every active filter')
      return keys
    }
    const original = await checkPage(records)
    await next.focus()
    await page.keyboard.press('Enter')
    const second = await checkPage(records,30)
    assert.ok(second.every(key=>!original.some(prior=>JSON.stringify(prior)===JSON.stringify(key))))
    await prev.focus()
    await page.keyboard.press('Space')
    assert.deepEqual(await checkPage(records),original)

    // A keyboard search is case-insensitive and pressing Enter stays on the local page.
    const text='aUcTiOn'
    await query.focus()
    await page.keyboard.type(text)
    await page.keyboard.press('Enter')
    assert.equal(page.url(),file)
    await checkPage(matches(text))
    await page.keyboard.press('Tab')
    assert.ok(await client.evaluate(el=>el===document.activeElement), 'search advances to client by keyboard')
    assert.ok(await client.evaluate(el=>el.matches(':focus-visible')), 'keyboard focus is visible')
    await page.keyboard.press('Tab')
    assert.ok(await evidence.evaluate(el=>el===document.activeElement), 'client advances to evidence by keyboard')
    await client.selectOption('era')
    await checkPage(matches(text,{client:'era'}))
    const other='forever'
    await client.selectOption(other)
    const filtered=matches(text,{client:other})
    await checkPage(filtered)
    assert.ok(filtered.length, 'auction search has entries on both clients')

    // Combine the other selectors using an existing result, then reset.
    const selected=filtered[0]
    await evidence.selectOption(selected.status)
    await family.selectOption(selected.family)
    await source.selectOption(selected.load)
    await checkPage(matches(text,{client:other,status:selected.status,family:selected.family,load:selected.load}))
    await query.fill('no-such-window-7fd928')
    await checkPage([])
    await reset.click()
    await count.waitFor()
    await page.waitForFunction(()=>document.querySelector('#query').value==='' &&
      document.querySelector('#prev').disabled && document.querySelectorAll('.row').length===30)
    assert.deepEqual(await checkPage(records),original)

    // Details must be operable without a mouse and report a real source link.
    const summary=rows.first().locator('summary')
    await summary.focus()
    await page.keyboard.press('Enter')
    assert.ok(await summary.evaluate(el=>el.parentElement.open))
    assert.ok(await rows.first().locator('details p').first().isVisible())
    const link=rows.first().getByRole('link',{name:'Source'})
    assert.match(await link.getAttribute('href'), /^https:\/\/github\.com\/Gethe\/wow-ui-source\/blob\/[a-f0-9]+\/Interface\/AddOns\/.+#L\d+$/)
    await page.keyboard.press('Space')
    assert.ok(!await summary.evaluate(el=>el.parentElement.open))

    // All rows export even when filtered and pagination is active.
    await client.selectOption('era')
    const downloaded=page.waitForEvent('download')
    const exportButton=page.getByRole('button',{name:'Export JSON'})
    await exportButton.focus()
    await page.keyboard.press('Enter')
    const download=await downloaded
    assert.equal(download.suggestedFilename(),'stock-windows.json')
    const exported=JSON.parse(await fs.readFile(await download.path(),'utf8'))
    assert.deepEqual(Object.keys(exported.builds).sort(),['era','forever'])
    for(const build of Object.values(exported.builds)){
      assert.match(build.pin,/^[a-f0-9]{40}$/)
      assert.ok(build.build)
    }
    const byKey=data=>data.slice().sort((a,b)=>(a.client+'\0'+a.name).localeCompare(b.client+'\0'+b.name))
    assert.deepEqual(byKey(exported.records),byKey(records))

    await reset.click()
    await page.waitForFunction(()=>document.querySelector('#client').value==='')
    for(const width of [1440,1024,720,390,320]){
      await page.setViewportSize({width,height:740})
      // Check collapsed and expanded content, including source references.
      const details=rows.first().locator('details')
      await details.evaluate(el=>el.open=true)
      assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth), `horizontal overflow at ${width}px`)
      await details.evaluate(el=>el.open=false)
      assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth), `collapsed overflow at ${width}px`)
    }
    await page.reload()
    await checkPage(records)
    assert.deepEqual(errors,[])
    assert.deepEqual(external,[])
    console.log('Offline window report search, filters, pagination, keyboard, export and responsive layout passed')
  } finally { await browser.close() }
}
main().catch(error=>{console.error(error);process.exitCode=1})

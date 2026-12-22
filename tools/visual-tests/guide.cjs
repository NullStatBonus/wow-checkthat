// Exercise the same local guide distributed in the toolkit.
'use strict'
const assert = require('node:assert/strict')
const path = require('node:path')
const {pathToFileURL} = require('node:url')
const {chromium} = require('playwright')

async function main() {
  const browser = await chromium.launch({headless:true})
  try {
    const page = await browser.newPage()
    await page.goto(pathToFileURL(path.resolve(__dirname, '../../docs/visual-setup.html')).href)
    const tabs = page.getByRole('tab')
    const panel = page.getByRole('tabpanel')
    async function check(name) {
      assert.equal(await panel.count(),1)
      assert.equal(await page.getByRole('tab',{selected:true}).textContent(),name)
      assert.ok(await panel.locator('h2').textContent()===name)
    }
    await check('Claude Code')
    await tabs.first().focus()
    await page.keyboard.press('ArrowRight')
    await check('Codex')
    await tabs.last().click()
    await check('Antigravity (agy)')
    await page.keyboard.press('Home')
    await check('Claude Code')
    await page.setViewportSize({width:360,height:740})
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),360)
    await page.reload()
    await check('Claude Code')
    console.log('Offline guide tabs, mobile layout and keyboard navigation passed')
  } finally { await browser.close() }
}
main().catch(error=>{console.error(error);process.exitCode=1})

'use strict';
const fs = require('node:fs/promises');
const { chromium, expect } = require('playwright/test');
const cdp = process.env.LANORA_QA_CDP;
const host = process.env.LANORA_QA_API;
let browser, page;
let stage = 'native WebView2 launch';
(async()=>{
  for (let i=0; i<30; ++i) {
    try { browser = await chromium.connectOverCDP(cdp, {timeout: 2000}); break; }
    catch { await new Promise(resolve=>setTimeout(resolve,300)); }
  }
  if (!browser) throw Error('CDP not available');
  for (let i=0; i<30; ++i) {
    page = browser.contexts().flatMap(c=>c.pages()).find(p=>/tauri\.localhost|tauri:\/\/localhost/.test(p.url()));
    if (page) break;
    await new Promise(resolve=>setTimeout(resolve,300));
  }
  if (!page) throw Error('LANORA WebView2 target not found');
  await expect.poll(()=>page.evaluate(()=>typeof window.__TAURI_INTERNALS__?.invoke)).toBe('function');
  console.log(process.env.LANORA_QA_RESULT_LABEL+' installed LANORA native WebView2 opened with real Tauri IPC.');
  stage = 'native launcher and passwordless authentication';
  const onboarding=page.getByRole('button',{name:'Continue',exact:true});
  const connect=page.getByRole('button',{name:'Connect to network',exact:true});
  await expect.poll(async()=>await onboarding.isVisible() || await connect.isVisible(),{timeout:15000}).toBe(true);
  if (await onboarding.isVisible()) {
    await page.locator('input[name=name]').fill('Windows QA');
    await onboarding.click();
    await page.locator('input[name=serverAddress]').fill(host);
    await page.getByRole('button',{name:'Connect to server',exact:true}).click();
  } else {
    await page.getByRole('textbox',{name:'Your server'}).fill(host);
    await page.getByRole('button',{name:'Connect to network',exact:true}).click();
  }
  // With the onboarding modal still active the underlying room may be inert
  // until the engine is ready; read only its DOM visibility, not its role tree.
  await expect(page.locator('.app-my-ip-copy')).toBeVisible({timeout:15000});
  if (await page.getByRole('dialog',{name:'Server Password'}).isVisible()) throw Error('Unexpected password prompt');
  console.log('Installed UI submitted server URL and entered the server network without a password.');
  await fs.writeFile(process.env.LANORA_QA_READY_MARKER, 'ready');
  const roomEnteredAt = Date.now();
  stage = 'real EasyTier virtual IP';
  const nativeStatus=()=>page.evaluate(()=>window.__TAURI_INTERNALS__.invoke('engine_status'));
  // Let the application do normal status checking. Repeated direct polling of
  // engine_status would contend with its own CLI process and mutex.
  await expect(page.locator('.app-my-ip-copy strong')).toHaveText(/^\d{1,3}(?:\.\d{1,3}){3}$/, {timeout:72000});
  const proof=await nativeStatus();
  if (!proof?.running || proof.state!=='tunnel_ready' || !proof.virtualIp) throw Error('Native result not ready');
  await expect(page.locator('.app-my-ip-copy strong')).toHaveText(proof.virtualIp,{timeout:10000});
  await fs.writeFile(process.env.LANORA_QA_NATIVE_RESULT,JSON.stringify({ip:proof.virtualIp}));
  console.log('Real EasyTier reported a virtual IP and the installed LANORA UI showed the same address '+Math.round((Date.now()-roomEnteredAt)/1000)+' seconds after network entry.');
})().catch(async()=>{
  let status='unavailable';
  try {
    const s=await page?.evaluate(()=>window.__TAURI_INTERNALS__.invoke('engine_status'));
    if(s) status=JSON.stringify({running:s.running===true,state:['stopped','connecting','tunnel_ready','failed'].includes(s.state)?s.state:'other',ipReported:typeof s.virtualIp==='string'});
  } catch{}
  const uiTimeout = await page?.getByText(/virtual IP arrived within a minute|verify a virtual IP within a minute/i).first().isVisible().catch(()=>false);
  console.error('Native Windows QA failed at '+stage+'; UI reported IP timeout: '+Boolean(uiTimeout)+'; redacted native status: '+status);
  process.exitCode=1;
}).finally(()=>{ process.exit(process.exitCode ?? 0); });

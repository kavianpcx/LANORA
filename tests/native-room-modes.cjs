'use strict';
const fs = require('node:fs/promises');
const {randomBytes} = require('node:crypto');
const {chromium, expect} = require('playwright/test');
const cdp = process.env.LANORA_QA_CDP;
const host = process.env.LANORA_QA_API;
const scenario = process.env.LANORA_QA_SCENARIO;
const roomPassword = 'Fixture!' + randomBytes(12).toString('hex');
let stage = 'native WebView2 launch';
async function roomRequest(path, payload, expected){
  const r = await fetch(host + '/api/v1/' + path,{
    method:'POST', headers:{'content-type':'application/json'}, body:JSON.stringify(payload)
  });
  if(r.status !== expected) throw Error('Unexpected room API status');
  return await r.json();
}
(async()=>{
  let browser, page;
  for(let i=0;i<36;i++){
    try { browser=await chromium.connectOverCDP(cdp,{timeout:1600}); break; }
    catch { await new Promise(r=>setTimeout(r,350)); }
  }
  if(!browser) throw Error('CDP not available');
  for(let i=0;i<36;i++){
    page=browser.contexts().flatMap(c=>c.pages()).find(p=>/tauri\.localhost|tauri:\/\/localhost/.test(p.url()));
    if(page)break;
    await new Promise(r=>setTimeout(r,350));
  }
  if(!page) throw Error('Installed app not present');
  await expect.poll(()=>page.evaluate(()=>typeof window.__TAURI_INTERNALS__?.invoke)).toBe('function');

  stage='server URL entry';
  const onboarding=page.getByRole('button',{name:'Continue',exact:true});
  const connect=page.getByRole('button',{name:'Connect to network',exact:true});
  await expect.poll(async()=>await onboarding.isVisible()||await connect.isVisible(),{timeout:15000}).toBe(true);
  if(await onboarding.isVisible()){
    await page.locator('input[name=name]').fill('Native QA '+scenario);
    await onboarding.click();
    await page.locator('input[name=serverAddress]').fill(host);
    await page.getByRole('button',{name:'Connect to server',exact:true}).click();
  } else {
    await page.getByRole('textbox',{name:'Your server'}).fill(host);
    await connect.click();
  }

  if(scenario==='direct'){
    stage='Direct URL-only entry';
    await expect(page.locator('.app-my-ip-copy')).toBeVisible({timeout:15000});
    await expect(page.getByRole('button',{name:'Create a room',exact:true})).toHaveCount(0);
    await expect(page.getByRole('dialog',{name:'Server Password'})).toHaveCount(0);
  } else {
    const launcher=page.getByRole('region',{name:'Shared server rooms'});
    stage='Shared launcher';
    await expect(launcher).toBeVisible({timeout:15000});
    await expect(launcher.getByRole('button',{name:'Create a room'})).toBeEnabled();
    await expect(launcher.getByRole('button',{name:'Join by room code'})).toBeEnabled();
    await expect(page.getByRole('dialog',{name:'Server Password'})).toHaveCount(0);
    if(scenario==='shared-host'){
      stage='Create room and display code';
      await launcher.getByRole('button',{name:'Create a room'}).click();
      await page.locator('input[name=roomName]').fill('Native host fixture');
      await page.getByRole('button',{name:'Create a room',exact:true}).last().click();
      const code=page.locator('.app-invite code');
      await expect(code).toHaveText(/^[A-Z0-9-]{8,24}$/i,{timeout:15000});
      stage='Host sets the optional room password';
      await page.getByRole('button',{name:'Room password',exact:true}).click();
      const dialog=page.getByRole('dialog',{name:'Room password'});
      await dialog.locator('input[name=roomPassword]').fill(roomPassword);
      await Promise.all([
        page.waitForResponse(r=>r.request().method()==='PATCH'&&/\/password$/.test(r.url())&&r.status()===200),
        dialog.getByRole('button',{name:'Save',exact:true}).click()
      ]);
      await expect(dialog).not.toBeVisible();
      const inviteCode=(await code.textContent()).trim();
      const username='Guest fixture';
      await roomRequest('rooms/join',{inviteCode,username},401);
      await roomRequest('rooms/join',{inviteCode,username,password:roomPassword},200);
    } else if(scenario==='shared-guest'){
      stage='Native guest joins using a room code and chosen password';
      const fixture=await roomRequest('rooms',{name:'Native invitation fixture',username:'Fixture host',password:roomPassword},201);
      await launcher.getByRole('button',{name:'Join by room code'}).click();
      await page.locator('input[name=code]').fill(fixture.inviteCode);
      const join=page.getByRole('button',{name:'Join room',exact:true});
      const joined=status=>page.waitForResponse(r=>r.request().method()==='POST'&&/\/rooms\/join$/.test(r.url())&&r.status()===status);
      await Promise.all([joined(401),join.click()]);
      const input=page.locator('input[name=password]');
      await expect(input).toBeVisible();
      await input.fill('Incorrect-fixture-password');
      await Promise.all([joined(401),join.click()]);
      await expect(input).toBeVisible();
      await input.fill(roomPassword);
      await Promise.all([joined(200),join.click()]);
      await expect(page.getByRole('button',{name:'Room password',exact:true})).toHaveCount(0);
    } else throw Error('Invalid scenario');
  }
  stage='Real EasyTier native virtual IP';
  const badge=page.locator('.app-my-ip-copy strong');
  await expect(badge).toHaveText(/^\d{1,3}(?:\.\d{1,3}){3}$/, {timeout:72000});
  const proof=await page.evaluate(()=>window.__TAURI_INTERNALS__.invoke('engine_status'));
  if(!proof?.running||proof.state!=='tunnel_ready'||!proof.virtualIp)throw Error('Native tunnel not ready');
  await expect(badge).toHaveText(proof.virtualIp);
  await fs.writeFile(process.env.LANORA_QA_NATIVE_RESULT, JSON.stringify({ip:proof.virtualIp}));
  console.log(scenario+': installed native UI, real API, virtual IP and intended room behavior passed.');
})().catch(err=>{
  // Do not dump DOM, invite codes, passwords, bearer tokens or test IPs.
  console.error(scenario+' failed at '+stage+' ('+err.name+').');
  process.exitCode=1;
}).finally(()=>process.exit(process.exitCode??0));

// Run with playwright-core available via NODE_PATH and CHROME set to a local browser.
const { chromium } = require('playwright-core');
const fs = require('node:fs');
const assert = require('node:assert/strict');
const {pathToFileURL} = require('node:url');
const path = require('node:path');
const url = pathToFileURL(path.resolve(__dirname,'../site/bridge/index.html')).href;
(async()=>{
  const relay=process.env.TEST_RELAY==='1';
  const secret=require('node:crypto').randomBytes(24).toString('hex');
  const turn=relay?new (require('node-turn'))({
    listeningIps:['127.0.0.1'],relayIps:['127.0.0.1'],listeningPort:34789,
    authMech:'long-term',credentials:{local:secret}
  }):null;
  turn?.start();
  const browser=await chromium.launch({executablePath:process.env.CHROME, headless:true});
  try {
    const a=await browser.newPage({locale:'en-US'});
    const b=await browser.newPage({locale:'tr-TR',viewport:{width:360,height:780}});
    for(const page of [a,b]){
      page.setDefaultTimeout(10000);
      page.on('pageerror',e=>console.error(e));
      await page.goto(url);
      await page.click('summary');
      await page.uncheck('#stun');
      await page.click('summary');
    }
    for(const accept of [false,true]){
      if(relay)for(const p of [a,b]){
        await p.evaluate(()=>document.querySelector('details').open=true);
        await p.check('#relay');
        await p.fill('#turn','turn:127.0.0.1:34789?transport=udp');
        await p.fill('#user','local');
        await p.fill('#pass',secret);
      }
      await a.click('#offer');
      await b.click('#join');
      await b.fill('#input','bad');
      await b.click('#apply');
      assert.ok(await b.textContent('#problem'));
      await a.waitForSelector('#out');
      await b.fill('#input',await a.inputValue('#out'));
      await b.click('#apply');
      await b.waitForSelector('#out');
      await a.fill('#input',await b.inputValue('#out'));
      await a.click('#apply');
      for(const p of [a,b])await p.waitForSelector('#confirm');
      assert.equal(await a.textContent('#fingerprint'),await b.textContent('#fingerprint'));
      assert.ok(await b.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      if(relay)for(const p of [a,b])await p.getByText('Global Relay · TURN',{exact:true}).waitFor();
      await a.click('#confirm');
      assert.equal(await a.isVisible('#send'),false);
      await b.click('#confirm');
      const bytes=Buffer.alloc(1048583);
      for(let i=0;i<bytes.length;i++)bytes[i]=i%251;
      for(const name of ['blocked.exe','örnek.bin']){
        await a.setInputFiles('#file',{name,mimeType:'application/octet-stream',buffer:bytes});
        await a.click('#send');
        if(name==='blocked.exe')assert.equal(await a.isVisible('#picker'),true);
      }
      await b.waitForSelector('#consent');
      assert.equal(await b.isVisible('#download'),false);
      if(!accept){
        await b.click('#reject');
        await a.getByText('File declined.').waitFor();
        await a.click('#reset');await b.click('#reset');
        console.log('Blocked extensions, consent and decline passed');
      }else{
        await b.click('#accept');
        await a.getByText('Transfer complete.').waitFor();
        const download=b.waitForEvent('download');
        await b.click('#download');
        const result=await download;
        assert.equal(result.suggestedFilename(),'örnek.bin');
        assert.ok(bytes.equals(fs.readFileSync(await result.path())));
        console.log('WebRTC transfer and byte comparison passed');
      }
    }
  }finally{turn?.stop();await browser.close()}
})().then(()=>process.exit(0)).catch(e=>{console.error(e);process.exit(1)});

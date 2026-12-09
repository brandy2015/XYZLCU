"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {randomUUID} = require("node:crypto");
const root = path.join(__dirname,"../Extension");
const url = "http://127.0.0.1:18790/xyzlcu-lab/" + "a".repeat(32) + "/index.html";
const popup = "safari-web-extension://xyzlcu/popup.html";
const identity = "xyzlcu";
const target = {tabId:42,windowId:9,url,documentToken:randomUUID()};
const listener = () => ({callback:null,addListener(fn){this.callback=fn;}});
const popupMessage = listener(), removed = listener(), updated = listener();
let active = {id:42,windowId:9,url};
let live = {...active};
let pausedGet = null;
let pausedWrite = null;
let rejectWrite = false;
let pausedIdentity = null;
let ports = [], writes = [], reads = [], queryCount=0, identityCalls=0, identityMode="match";
const journalKey = "xyzlcu-lab-receipts-v1";
let journalStore = {}, storageMode = "ok", pausedStorage = null, storageEntered = null;
let receiptMode = "match";
let clock = 1700000000000;
const sessionStorage = {
  async get(key) {
    assert.equal(key,journalKey);
    if (storageMode==="readError") throw new Error("storage read failed");
    return Object.hasOwn(journalStore,key) ? {[key]:copy(journalStore[key])} : {};
  },
  async set(value) {
    assert.deepEqual(Object.keys(value),[journalKey]);
    const entries=value[journalKey];
    if (storageEntered) storageEntered();
    if (pausedStorage) await pausedStorage;
    const last=entries.at(-1);
    if (storageMode==="denyPrepared" && last.phase==="prepared") throw new Error("prepare failed");
    if (storageMode==="denyCompletion" && last.phase==="completed") throw new Error("completion failed");
    if (storageMode==="dropPrepared" && last.phase==="prepared") return;
    journalStore=copy(value);
    if(storageMode==="dropOlder" && journalStore[journalKey].length>1)journalStore[journalKey].shift();
  }
};
const browser = {
  storage:{session:sessionStorage},
  runtime: {
    id:identity,onMessage:popupMessage,getURL:()=>popup,
    getManifest:()=>({version:"0.1.5"}),
    async sendNativeMessage(name,request){
      assert.equal(name,"com.xyztech.xyzlcu.weblab");
      assert.equal(request.kind,"lab-identify");assert.equal(request.version,1);
      identityCalls++;
      if(pausedIdentity)await pausedIdentity;
      if(identityMode==="unavailable")throw new Error("native unavailable");
      return {code:"LAB_NATIVE_IDENTITY",version:1,requestId:identityMode==="stale"?randomUUID():request.requestId,
        extensionId:"com.xyztech.xyzlcu.weblab.Extension",
        manifestVersion:identityMode==="mismatch"?"0.1.0":"0.1.5",
        nativeMarketingVersion:"1.1.5",nativeBuildVersion:"1.1.5",verified:false};
    },
    connectNative(name){
      assert.equal(name,"com.xyztech.xyzlcu.weblab");
      const port={onMessage:listener(),onDisconnect:listener()};
      ports.push(port);
      return port;
    }
  },
  tabs:{
    onRemoved:removed,onUpdated:updated,
    async query(){queryCount++;return [active];},
    async get(id){assert.equal(id,42);return pausedGet ? await pausedGet : live;},
    async sendMessage(id,message,options){
      assert.equal(id,42);assert.equal(options.frameId,0);
      if(message.kind==="lab-bind")return {...target};
      if(message.kind==="lab-revoke")return {revoked:true};
      if(message.kind==="lab-verify"){
        reads.push({id,request:message.request});
        return {version:1,requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true,changed:false,dispatched:false};
      }
      assert.equal(message.kind,"lab-replace");
      writes.push({id,request:message.request});
      if(pausedWrite)await pausedWrite;
      if(rejectWrite)throw new Error("delivery uncertain");
      if(receiptMode==="malformed")return {version:1,requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true,changed:true,dispatched:true,unexpected:"must not store"};
      return {version:1,requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true,changed:true,dispatched:true};
    }
  }
};
function loadBackground(){
  const context=vm.createContext({browser,URL,console,crypto:{randomUUID},setTimeout,clearTimeout,Date:{now:()=>clock}});
  for(const file of ["protocol.js","background.js"]){
    vm.runInContext(fs.readFileSync(path.join(root,file),"utf8"),context,{filename:file});
  }
}
loadBackground();
const copy = value=>JSON.parse(JSON.stringify(value));
function send(kind,sender={id:identity,url:popup}){
  return new Promise((resolve,reject)=>{
    try{
      const accepted=popupMessage.callback({kind},sender,x=>resolve(copy(x)));
      if(accepted===false)resolve({ignored:true});
    }catch(e){reject(e);}
  });
}
const request = (overrides={})=>({version:1,requestId:randomUUID(),operation:"replaceText",
  target:{...target},fieldId:"notes",expected:"Before",value:"After",...overrides});
const native=(r,port=ports.at(-1))=>port.onMessage.callback({userInfo:{requestJSON:JSON.stringify(r)}});
const receipt=async()=> (await send("lab-status")).receipt;
let count=0;
function check(name){count++;console.log("PASS",name);}
(async()=>{
  assert.deepEqual(await send("lab-bind",{id:identity,url,tab:{id:42}}),{ignored:true});
  assert.equal(queryCount,0); check("content page cannot authorize binding");
  active={id:42,windowId:9,url:"https://example.com/"};
  assert.equal((await send("lab-bind")).code,"NOT_A_LAB_TAB");assert.equal(ports.length,0);
  check("nonlab origin refused");
  active={id:42,windowId:9,url};
  assert.equal((await send("lab-identify")).code,"NATIVE_IDENTITY_MATCH");
  assert.equal(ports.length,0);check("read-only version probe does not bind or open a port");
  identityMode="mismatch";
  assert.equal((await send("lab-bind")).code,"NATIVE_IDENTITY_MISMATCH");
  assert.equal(ports.length,0);assert.equal((await send("lab-status")).target,null);
  check("old native manifest cannot authorize a new binding");
  identityMode="stale";
  assert.equal((await send("lab-bind")).code,"NATIVE_IDENTITY_MISMATCH");
  assert.equal(ports.length,0);check("unmatched native identity nonce refused");
  identityMode="unavailable";
  assert.equal((await send("lab-bind")).code,"NATIVE_IDENTITY_UNAVAILABLE");
  assert.equal(ports.length,0);check("unavailable native identity refuses binding");
  identityMode="match";
  live={id:42,windowId:10,url};
  assert.equal((await send("lab-bind")).code,"TARGET_CHANGED");
  assert.equal(ports.length,0);check("changed target during identity check refuses binding");
  live={...active};
  let identityRelease;
  pausedIdentity=new Promise(resolve=>{identityRelease=resolve;});
  const pendingBind=send("lab-bind");
  await new Promise(resolve=>setImmediate(resolve));
  active={id:100,windowId:10,url:"https://example.com/"};
  identityRelease();await pendingBind.then(r=>assert.equal(r.code,"TARGET_CHANGED"));
  pausedIdentity=null;active={...live};
  check("tab switched during identity challenge cannot be bound");
  assert.equal((await send("lab-connect-diagnostic")).code,"PORT_OBJECT_CREATED");
  const diag=ports.at(-1);
  assert.equal((await send("lab-status")).target,null);
  assert.equal((await send("lab-status")).transportProbe,null);
  check("explicit diagnostic connection does not bind any tab");
  const probeId=randomUUID();
  await diag.onMessage.callback({name:"xyzlcu.lab.probe.v1",userInfo:{probeId}});
  assert.equal((await send("lab-status")).transportProbe.probeId,probeId);
  assert.equal((await send("lab-status")).receipt,null);
  assert.equal(writes.length,0);assert.equal(reads.length,0);
  check("native diagnostic nonce received without any page dispatch");
  await diag.onMessage.callback({name:"xyzlcu.lab.replace.v1",userInfo:{probeId:randomUUID()}});
  await diag.onMessage.callback({name:"xyzlcu.lab.probe.v1",userInfo:{probeId:randomUUID(),requestJSON:"bad"}});
  assert.equal((await send("lab-status")).transportProbe.probeId,probeId);
  check("wrong or mixed diagnostic envelope refused");
  const flatProbe=randomUUID();
  await diag.onMessage.callback({name:"xyzlcu.lab.probe.v1",probeId:flatProbe});
  assert.equal((await send("lab-status")).transportProbe.probeId,flatProbe);
  check("explicit flat diagnostic envelope received without page dispatch");
  diag.onDisconnect.callback();
  assert.equal((await send("lab-status")).transportProbe,null);
  await diag.onMessage.callback({userInfo:{probeId}});
  assert.equal((await send("lab-status")).transportProbe,null);
  check("disconnect clears diagnostic receipt and ignores stale port");
  const binding=await send("lab-bind");
  assert.deepEqual(binding.target,target);assert.equal(binding.nativeConnected,true);check("explicit lab document binding");
  assert.equal((await send("lab-bind")).code,"REVOKE_EXISTING_BINDING_FIRST");check("second binding refused");
  active={id:100,windowId:10,url:"https://example.com/"};
  const valid=request();
  await native(valid);
  assert.equal(writes.length,1);assert.deepEqual(copy(writes[0].request),valid);
  assert.equal((await receipt()).requestId,valid.requestId);check("native command routes only to pinned background tab");
  await ports.at(-1).onMessage.callback({name:"xyzlcu.lab.verify.v1",userInfo:{requestJSON:JSON.stringify(request())}});
  assert.equal((await receipt()).code,"INVALID_MESSAGE_NAME");assert.equal(writes.length,1);
  check("operation and native message name must agree");
  await ports.at(-1).onMessage.callback({requestJSON:JSON.stringify(request()),userInfo:{requestJSON:JSON.stringify(request())}});
  assert.equal(writes.length,1);check("ambiguous native message envelope refused");
  const verification = {...request(),operation:"verifyText"};
  delete verification.value;
  await native(verification);
  assert.equal(reads.length,1);assert.equal(writes.length,1);
  assert.deepEqual(copy(reads[0].request),verification);
  assert.equal((await receipt()).verified,true);check("independent verification routes without write");
  await native({...verification,requestId:randomUUID(),value:"not allowed"});
  assert.equal((await receipt()).code,"INVALID_REQUEST");assert.equal(reads.length,1);assert.equal(writes.length,1);
  check("verification containing mutation value refused");
  await native(request({target:{...target,documentToken:randomUUID()}}));
  assert.equal((await receipt()).code,"TARGET_NOT_AUTHORIZED");assert.equal(writes.length,1);check("wrong document token refused");
  await native(request({target:{...target,tabId:100}}));
  assert.equal((await receipt()).code,"TARGET_NOT_AUTHORIZED");assert.equal(writes.length,1);check("wrong tab refused");
  await native(request({operation:"submit"}));
  assert.equal((await receipt()).code,"INVALID_REQUEST");assert.equal(writes.length,1);check("unsupported operation refused");
  live={id:42,windowId:10,url};
  await native(request());
  assert.equal((await receipt()).code,"TARGET_CHANGED");assert.equal(writes.length,1);check("moved tab invalidates binding");
  live={id:42,windowId:9,url};active={...live};
  assert.ok((await send("lab-bind")).target);
  updated.callback(42,{status:"loading"});
  await native(request());assert.equal((await receipt()).code,"TARGET_NOT_AUTHORIZED");
  assert.equal(writes.length,1);check("navigation invalidates binding");
  assert.ok((await send("lab-bind")).target);
  const oldPort=ports.at(-1);
  oldPort.onDisconnect.callback();
  assert.equal((await send("lab-status")).nativeConnected,false);
  assert.equal((await send("lab-status")).target,null);
  await native(request(),oldPort);assert.equal(writes.length,1);check("disconnected native port refuses delivery");
  assert.ok((await send("lab-bind")).target);
  oldPort.onDisconnect.callback();
  assert.equal((await send("lab-status")).nativeConnected,true);check("stale disconnect cannot clear current port");
  let release;
  pausedGet=new Promise(resolve=>{release=resolve;});
  const pending=native(request());
  assert.equal((await send("lab-revoke")).revoked,true);
  release(live);await pending;pausedGet=null;
  assert.equal(writes.length,1);assert.equal((await receipt()).code,"TARGET_CHANGED");
  check("revocation during identity read prevents dispatch");
  assert.ok((await send("lab-bind")).target);
  removed.callback(42);await native(request());
  assert.equal((await receipt()).code,"TARGET_NOT_AUTHORIZED");assert.equal(writes.length,1);
  check("closed tab cannot receive command");
  assert.ok((await send("lab-bind")).target);
  let releaseWrite;
  pausedWrite=new Promise(resolve=>{releaseWrite=resolve;});
  const pendingWrite=native(request());
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal(writes.length,2);
  ports.at(-1).onDisconnect.callback();
  releaseWrite();await pendingWrite;pausedWrite=null;
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal((await receipt()).verified,false);
  check("late success after disconnect cannot verify dispatch");
  assert.ok((await send("lab-bind")).target);
  rejectWrite=true;
  await native(request());
  rejectWrite=false;
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal((await receipt()).dispatched,true);
  assert.equal((await receipt()).verified,false);
  assert.equal(writes.length,3);
  check("failed mutation transport reports uncertain attempted dispatch, without replay");
  // A fresh VM represents Safari unloading the nonpersistent background
  // context. Only the mocked browser-owned session storage survives.
  const oldStore=copy(journalStore);
  const originalEntry=oldStore[journalKey].find(entry=>entry.requestId===valid.requestId);
  assert.equal(originalEntry.phase,"completed");assert.equal(originalEntry.receipt.verified,true);
  assert.ok(oldStore[journalKey].some(entry=>entry.requestId===verification.requestId && entry.receipt.verified));
  for(const entry of oldStore[journalKey]){
    assert.deepEqual(Object.keys(entry).sort(),["createdAt","expiresAt","operation","phase","receipt","requestId"]);
    if(entry.receipt)assert.deepEqual(Object.keys(entry.receipt).sort(),["changed","code","dispatched","requestId","verified","version"]);
  }
  const serialized=JSON.stringify(oldStore);
  assert.ok(!serialized.includes(url) && !serialized.includes(target.documentToken) &&
    !serialized.includes('"fieldId"') && !serialized.includes('"expected"') &&
    !serialized.includes('"value"') && !serialized.includes('"tabId"') && !serialized.includes('"windowId"'));
  check("journal contains only bounded metadata, never page data or authority");
  const priorWrites=writes.length;
  const priorPorts=ports.length;
  loadBackground();
  let status=await send("lab-status");
  assert.equal(status.target,null);assert.equal(status.nativeConnected,false);assert.equal(status.receipt,null);
  assert.equal(ports.length,priorPorts);assert.equal(writes.length,priorWrites);
  assert.equal(status.transactionJournal.available,true);
  assert.ok(status.transactionJournal.recentReceipts.some(entry=>entry.requestId===valid.requestId && entry.historical && entry.receipt.verified));
  check("completed receipt survives background reload without restoring port or binding");
  assert.ok((await send("lab-bind")).target);
  await native(valid);
  assert.equal((await receipt()).code,"REPLAY_REFUSED");assert.equal(writes.length,priorWrites);
  check("recorded request ID cannot replay even after explicit new binding");
  browser.storage={};
  await native(request());assert.equal((await receipt()).code,"RECEIPT_JOURNAL_UNAVAILABLE");
  assert.equal(writes.length,priorWrites);assert.equal((await send("lab-status")).transactionJournal.available,false);
  browser.storage={session:sessionStorage};
  check("unsupported session storage refuses mutation without fallback");
  for(const mode of ["readError","denyPrepared","dropPrepared"]){
    storageMode=mode;await native(request());
    assert.equal((await receipt()).code,"RECEIPT_JOURNAL_UNAVAILABLE");assert.equal(writes.length,priorWrites);
  }
  storageMode="ok";
  check("journal read, prepare and readback failures refuse before dispatch");
  const saved=copy(journalStore);
  journalStore={[journalKey]:[{unexpected:"corrupt"}]};
  await native(request());assert.equal((await receipt()).code,"RECEIPT_JOURNAL_UNAVAILABLE");assert.equal(writes.length,priorWrites);
  journalStore=copy(saved);
  storageMode="dropOlder";
  await native(request());assert.equal((await receipt()).code,"RECEIPT_JOURNAL_UNAVAILABLE");assert.equal(writes.length,priorWrites);
  storageMode="ok";journalStore=copy(saved);
  check("corrupt or incomplete journal readback fails closed");
  let releaseStorage,entered;
  pausedStorage=new Promise(resolve=>{releaseStorage=resolve;});
  const storageStarted=new Promise(resolve=>{entered=resolve;});
  storageEntered=entered;
  const revokedRequest=request();
  const waiting=native(revokedRequest);
  await storageStarted;
  assert.equal((await send("lab-revoke")).revoked,true);
  pausedStorage=null;storageEntered=null;releaseStorage();
  await waiting;
  assert.equal(writes.length,priorWrites);assert.equal((await receipt()).code,"TARGET_CHANGED");
  assert.equal(journalStore[journalKey].find(entry=>entry.requestId===revokedRequest.requestId).receipt.dispatched,false);
  check("revocation during journal IPC prevents dispatch and records denial");
  assert.ok((await send("lab-bind")).target);
  let resumeWrite;
  pausedWrite=new Promise(resolve=>{resumeWrite=resolve;});
  const firstRequest=request(),concurrentRequest=request();
  const firstWrite=native(firstRequest);
  for(let i=0;i<20 && writes.length===priorWrites;i++)await new Promise(resolve=>setImmediate(resolve));
  assert.equal(writes.length,priorWrites+1);
  await native(concurrentRequest);assert.equal((await receipt()).code,"BUSY");
  pausedWrite=null;resumeWrite();await firstWrite;
  assert.equal((await receipt()).requestId,firstRequest.requestId);
  assert.equal(journalStore[journalKey].find(entry=>entry.requestId===firstRequest.requestId).receipt.verified,true);
  assert.ok(!journalStore[journalKey].some(entry=>entry.requestId===concurrentRequest.requestId));
  check("concurrent busy rejection cannot corrupt another request receipt");
  receiptMode="malformed";
  const malformed=request();
  await native(malformed);receiptMode="match";
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal((await receipt()).verified,false);
  assert.equal(writes.length,priorWrites+2);
  assert.ok(!JSON.stringify(journalStore).includes("must not store"));
  check("malformed content receipt is not stored or reported as success");
  storageMode="denyCompletion";
  const uncertain=request();
  await native(uncertain);storageMode="ok";
  assert.equal(writes.length,priorWrites+3);
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal(journalStore[journalKey].find(entry=>entry.requestId===uncertain.requestId).phase,"prepared");
  loadBackground();
  status=await send("lab-status");
  assert.equal(status.target,null);assert.equal(status.nativeConnected,false);
  const recovered=status.transactionJournal.recentReceipts.find(entry=>entry.requestId===uncertain.requestId);
  assert.equal(recovered.code,"OUTCOME_UNCERTAIN");assert.equal(recovered.verified,false);
  assert.equal(recovered.dispatchMayHaveOccurred,true);
  assert.equal(writes.length,priorWrites+3);
  check("lost completion stays uncertain after reload with no automatic replay");
  assert.ok((await send("lab-bind")).target);
  await native(uncertain);
  assert.equal((await receipt()).code,"REPLAY_REFUSED");assert.equal(writes.length,priorWrites+3);
  const verifyAgain={...request(),operation:"verifyText"};
  delete verifyAgain.value;
  await native(verifyAgain);assert.equal((await receipt()).verified,true);
  assert.equal(writes.length,priorWrites+3);
  assert.equal(journalStore[journalKey].find(entry=>entry.requestId===uncertain.requestId).phase,"prepared");
  check("fresh read-only verification does not erase or replay uncertain write");
  const beforeClock=clock;
  clock--;
  await native(request());assert.equal((await receipt()).code,"RECEIPT_JOURNAL_UNAVAILABLE");
  assert.equal(writes.length,priorWrites+3);
  clock=beforeClock;
  check("backward clock change cannot prolong receipt admission");
  journalStore={[journalKey]:Array.from({length:128},()=>({
    requestId:randomUUID(),operation:"replaceText",createdAt:clock,expiresAt:clock+600000,phase:"prepared",receipt:null
  }))};
  await native(request());assert.equal((await receipt()).code,"RECEIPT_JOURNAL_CAPACITY");
  assert.equal(writes.length,priorWrites+3);
  assert.equal((await send("lab-status")).transactionJournal.recentReceipts.length,8);
  clock+=600001;
  await native(request());assert.equal((await receipt()).verified,true);
  assert.equal(journalStore[journalKey].length,1);
  assert.equal(writes.length,priorWrites+4);
  check("bounded journal refuses full admission and prunes only expired evidence");
  assert.equal(count,44);
  console.log("BACKGROUND_ROUTING_RESULT",count+"/44");
})().catch(error=>{console.error(error);process.exitCode=1;});

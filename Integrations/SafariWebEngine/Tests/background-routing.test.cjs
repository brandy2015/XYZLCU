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
let ports = [], writes = [], reads = [], queryCount=0;
const browser = {
  runtime: {
    id:identity,onMessage:popupMessage,getURL:()=>popup,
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
        return {requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true,changed:false,dispatched:false};
      }
      assert.equal(message.kind,"lab-replace");
      writes.push({id,request:message.request});
      return {requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true};
    }
  }
};
const context = vm.createContext({browser,URL,console});
for(const file of ["protocol.js","background.js"]){
  vm.runInContext(fs.readFileSync(path.join(root,file),"utf8"),context,{filename:file});
}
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
  const binding=await send("lab-bind");
  assert.deepEqual(binding.target,target);assert.equal(binding.nativeConnected,true);check("explicit lab document binding");
  assert.equal((await send("lab-bind")).code,"REVOKE_EXISTING_BINDING_FIRST");check("second binding refused");
  active={id:100,windowId:10,url:"https://example.com/"};
  const valid=request();
  await native(valid);
  assert.equal(writes.length,1);assert.deepEqual(copy(writes[0].request),valid);
  assert.equal((await receipt()).requestId,valid.requestId);check("native command routes only to pinned background tab");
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
  assert.equal(count,16);
  console.log("BACKGROUND_ROUTING_RESULT",count+"/16");
})().catch(error=>{console.error(error);process.exitCode=1;});

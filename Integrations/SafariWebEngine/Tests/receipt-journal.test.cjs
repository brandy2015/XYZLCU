"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {randomUUID} = require("node:crypto");
const root=path.join(__dirname,"../Extension");
const context=vm.createContext({URL,crypto:{randomUUID},console,setTimeout,clearTimeout});
for(const file of ["protocol.js","receipt-journal.js"])
    vm.runInContext(fs.readFileSync(path.join(root,file),"utf8"),context,{filename:file});
const protocol=context.XYZLCULab, factory=context.XYZLCUReceiptJournal;
const copy=value=>JSON.parse(JSON.stringify(value));
const request=(operation="replaceText")=>({version:1,requestId:randomUUID(),operation,
    target:{tabId:5,windowId:9,url:"http://127.0.0.1:18790/xyzlcu-lab/"+"a".repeat(32)+"/index.html",
        documentToken:randomUUID()},fieldId:"notes",expected:"Synthetic old",
    ...(operation==="replaceText"?{value:"Synthetic new"}:{})});
function memory(){
    const rows=new Map();
    let now=0;
    const transaction=async (mode,edit)=>{
        const plan=edit([...rows.values()].map(copy));
        if(mode==="readonly")assert.ok(!Object.hasOwn(plan,"put")&&!Object.hasOwn(plan,"remove"));
        if(plan.remove!==undefined)rows.delete(plan.remove);
        if(plan.put!==undefined)rows.set(plan.put.requestId,copy(plan.put));
        return copy(plan.value);
    };
    return {rows,make:()=>factory.create(randomUUID(),transaction,()=>++now)};
}
let checks=0;
function check(name){checks++;console.log("PASS",name);}
(async()=>{
    const store=memory(), a=store.make(), b=store.make();
    const first=request(), exact=protocol.result(first,"VERIFIED_DOM_VALUE",true,true,true);
    assert.equal(await a.begin(first),"PREPARED");
    assert.equal(await b.begin(first),"REPLAY_REFUSED");
    assert.equal((await a.read())[0].phase,"prepared");
    assert.equal((await b.read())[0].phase,"outcome-uncertain");
    check("prepared UUID cannot be admitted by another context");
    await assert.rejects(b.complete(first,exact));
    assert.equal((await b.read())[0].receipt,null);
    check("wrong context cannot complete a prepared record");
    await assert.rejects(a.complete(first,{...exact,verified:false}));
    await assert.rejects(a.complete(first,{...exact,extra:"text"}));
    assert.equal((await a.read())[0].receipt,null);
    check("malformed completion never overwrites prepared metadata");
    await a.complete(first,exact);
    const saved=copy((await b.read())[0]);
    assert.equal(saved.historical,true);
    assert.equal(saved.phase,"completed");
    assert.deepEqual(saved.receipt,copy(exact));
    await assert.rejects(a.complete(first,protocol.result(first,"OUTCOME_UNCERTAIN",false,false,true)));
    assert.deepEqual((await b.read())[0],saved);
    check("completed receipt immutable and historical across contexts");
    const pending=request("verifyText");
    assert.equal(await a.begin(pending),"PREPARED");
    const denied=protocol.result(pending,"VALUE_MISMATCH");
    assert.equal(protocol.validReceipt("verifyText",pending.requestId,{...denied,dispatched:true}),false);
    assert.equal(protocol.validReceipt("verifyText",pending.requestId,{...denied,code:"UNCHANGED",verified:true}),false);
    assert.equal(protocol.validReceipt("verifyText",pending.requestId,protocol.result(pending,"VERIFIED_DOM_VALUE",true)),true);
    check("read-only receipt cannot claim a mutation");
    for(let i=0;i<30;i++){
        const r=request();
        assert.equal(await a.begin(r),"PREPARED");
        await a.complete(r,protocol.result(r,"UNCHANGED",true));
    }
    assert.equal(store.rows.size,32);
    const extra=request();
    assert.equal(await a.begin(extra),"PREPARED");
    assert.equal(store.rows.size,32);
    assert.equal(store.rows.has(first.requestId),false);
    assert.equal(store.rows.has(pending.requestId),true);
    check("retention evicts only oldest completed receipt, never pending");
    const full=memory(), f=full.make();
    for(let i=0;i<32;i++)assert.equal(await f.begin(request()),"PREPARED");
    assert.equal(await f.begin(request()),"JOURNAL_CAPACITY");
    assert.equal(full.rows.size,32);
    check("all-pending capacity refuses instead of dropping uncertainty");
    const corrupt=[...store.rows.values()][0];
    store.rows.set(corrupt.requestId,{...corrupt,target:{url:"never retain"}});
    await assert.rejects(a.read());
    await assert.rejects(a.begin(request()));
    check("unexpected stored fields fail closed without destructive repair");
    assert.equal(store.rows.size,32);
    check("corrupt records remain available for inspection rather than clearing");
    assert.equal(checks,9);
    console.log("RECEIPT_JOURNAL_POLICY_RESULT",checks+"/9");
})().catch(error=>{console.error(error);process.exitCode=1;});

import {run_json} from '../_build/host/engine.mjs'
import {readFileSync,readdirSync} from 'node:fs'
import test from 'node:test'
import assert from 'node:assert/strict'
const call = request => JSON.parse(run_json(JSON.stringify(request)))
function solve(input,options={}){
 const r=call({input,...options})
 assert.equal(r.ok,true,JSON.stringify(r))
 assert.equal(call({input,audit:r.result}).ok,true,JSON.stringify(r))
 return r.result
}
test('reject bad numeric fields, typos and forged results',()=>{
 const {input}=JSON.parse(readFileSync('examples/parallel.json'))
 const p=solve(input)
 assert.equal(call({input,audit:{...p,cost:p.cost+.5}}).ok,false)
 assert.equal(call({input:{...input,extra:1}}).ok,false)
 assert.equal(call({input,typo:1}).ok,false)
 const bad={...p,paid:0,cost:0,transfers:[],remaining:input.accounts,reachable:['A','B'],cut_capacity:0}
 assert.equal(call({input,audit:bad}).ok,false)
 const costly={...p,cost:42,transfers:[{lane:'AB1',amount:6}]}
 assert.equal(call({input,audit:costly}).ok,false)
 input.lanes[0].fee=1.5
 assert.equal(call({input}).ok,false)
})
let seed=71397
function rand(k){
 seed=(Math.imul(1664525,seed)+1013904223)>>>0
 return Math.floor(seed/4294967296*k)
}
for(const path of readdirSync('examples').filter(n=>n.endsWith('.json'))){
 test(path,()=>{
  const {input}=JSON.parse(readFileSync('examples/'+path))
  const p=solve(input)
  assert.deepEqual(solve(input),p)
  assert.equal(call({input,audit:{...p,cost:p.cost+1}}).ok,false)
  check(input,p)
 })
}
function check(l,p){
 let paid=-1,fee=Infinity
 const ids=l.accounts.map(a=>a.id)
 const left=l.accounts.map(a=>a.balance)
 const due=left.reduce((sum,b)=>sum+Math.max(0,b),0)
 function walk(i,cost){
  if(i===l.lanes.length){
   if(left.some((b,j)=>b<Math.min(0,l.accounts[j].balance)||b>Math.max(0,l.accounts[j].balance)))return
   const flow=due-left.reduce((sum,v)=>sum+Math.max(0,v),0)
   if(flow>paid||flow===paid&&cost<fee){paid=flow;fee=cost}
   return
  }
  const e=l.lanes[i],a=ids.indexOf(e.src),b=ids.indexOf(e.dst)
  for(let n=0;n<=e.limit;n++){
   left[a]+=n; left[b]-=n
   walk(i+1,cost+n*e.fee)
   left[a]-=n; left[b]+=n
  }
 }
 walk(0,0)
 assert.deepEqual([p.paid,p.cost,p.cut_capacity],[paid,fee,paid],JSON.stringify(l))
}
test('400 fixed-seed networks vs exhaustive lane enumeration',()=>{
 for(let i=0;i<400;i++){
  const x=rand(4),y=rand(4)
  const accounts=[-x,-y,x,y].map((balance,j)=>({balance,id:String(j)}))
  const lanes=Array.from({length:1+rand(7)},(_,j)=>{
    const a=rand(4)
    return {id:'lane'+j,src:String(a),dst:String((a+1+rand(3))%4),limit:rand(3),fee:rand(5)}
  })
  const l={accounts,lanes}
  check(l,solve(l))
 }
})
test('invalid inputs',()=>{
 const {input}=JSON.parse(readFileSync('examples/blocked.json'))
 for(const patch of [{accounts:input.accounts.slice(1)},{lanes:[...input.lanes,...input.lanes]},{lanes:[{...input.lanes[0],fee:-1}]}])assert.equal(call({input:{...input,...patch}}).ok,false)
})

test('a billion per hop stays an exact JSON integer and can be audited', () => {
 const accounts = [-1000000,0,0,1000000].map((balance,i)=>({id:String(i),balance}))
 const lanes = [0,1,2].map(i=>({id:'p'+i,src:String(i),dst:String(i+1),limit:1000000,fee:1000}))
 const input={accounts,lanes}
 const p=solve(input)
 assert.equal(p.cost,3000000000)
 for(const cost of [-1,3000000001,1024000000001,'3000000000']) {
   assert.equal(call({input,audit:{...p,cost}}).ok,false)
 }
 for(const token of ['1e3','1000.0000000000000001','1000,"fee":1','1000,"\\u0066ee":1']){
   const raw=JSON.stringify({input}).replace('"fee":1000','"fee":'+token)
   assert.equal(JSON.parse(run_json(raw)).ok,false,token)
 }
})

function expectedCut(l, p) {
 const source = new Set(p.reachable)
 const payers = l.accounts.filter(a=>a.balance<0 && !source.has(a.id))
   .map(a=>({id:a.id,capacity:-a.balance}))
 const receivers = l.accounts.filter(a=>a.balance>0 && source.has(a.id))
   .map(a=>({id:a.id,capacity:a.balance}))
 const lanes = l.lanes.filter(e=>source.has(e.src) && !source.has(e.dst))
   .map(e=>({id:e.id,capacity:e.limit}))
 const total = [...payers,...lanes,...receivers].reduce((sum,c)=>sum+c.capacity,0)
 assert.equal(total,p.paid)
 return {payers,lanes,receivers,total}
}

function compare(input, changes) {
 const response = call({input,changes})
 assert.ok(response.ok,JSON.stringify(response))
 const r = response.result
 const updated = new Map(changes.map(c=>[c.lane,c.limit]))
 const revised = {...input,lanes:input.lanes.map(l=>({...l,limit:updated.get(l.id)??l.limit}))}
 check(input,r.before)
 check(revised,r.after)
 assert.ok(call({input,changes,audit:r}).ok)
 assert.deepEqual(r.before_cut,expectedCut(input,r.before))
 assert.deepEqual(r.after_cut,expectedCut(revised,r.after))
 const amount = (settlement,lane)=>settlement.transfers.find(t=>t.lane===lane)?.amount??0
 assert.deepEqual(r.movements,input.lanes.map(({id})=>({
  lane:id,before:amount(r.before,id),after:amount(r.after,id)
 })).filter(m=>m.before!==m.after))
 assert.equal(r.paid_delta,r.after.paid-r.before.paid)
 assert.equal(r.cost_delta,r.after.cost-r.before.cost)
 return r
}

test('600 proposed changes vs two independent exhaustive searches per network',()=>{
 for(let i=0;i<600;i++){
  const x=rand(4),y=rand(4),z=rand(4)
  const accounts=[-x,0,-y,z,x+y-z].map((balance,j)=>({balance,id:String(j)}))
  const lanes=Array.from({length:1+rand(7)},(_,j)=>{
    const a=rand(5)
    return {id:'lane'+j,src:String(a),dst:String((a+1+rand(4))%5),limit:rand(3),fee:rand(6)}
  })
  const changes=lanes.filter(()=>rand(2)).map(l=>({lane:l.id,limit:rand(4)}))
  compare({accounts,lanes}, changes)
 }
})
test('changes replace absolute limits and all comparison fields are replayable',()=>{
 const {input,changes}=JSON.parse(readFileSync('examples/expand.json'))
 const r=compare(input,changes)
 assert.deepEqual([r.before.paid,r.after.paid,r.paid_delta,r.cost_delta],[5,8,3,6])
 for(const patch of [{changes:[]},{cost_delta:0},{paid_delta:1},{after:r.before},
                     {before_cut:r.after_cut},{movements:[]},{unknown:1}]) {
  assert.equal(call({input,changes,audit:{...r,...patch}}).ok,false)
 }
 for(const list of [[...changes,...changes],[{lane:'no',limit:1}],[{...changes[0],limit:1.5}],
                    [{...changes[0],typo:true}],null]) {
  assert.equal(call({input,changes:list}).ok,false)
 }
})

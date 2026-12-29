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

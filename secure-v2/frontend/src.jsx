import React,{useState} from 'react';import{createRoot}from'react-dom/client';
const empty={name:'',sku:'',category:'',supplier:'',quantity:0,price:0};
function App(){const [token,T]=useState(''),[email,E]=useState(''),[password,P]=useState(''),[rows,R]=useState([]),[form,F]=useState(empty),[id,I]=useState(''),[search,S]=useState(''),[msg,M]=useState('');
async function api(path, method = 'GET', body, authToken = token) {
  const headers = {};
  if (body != null) headers['Content-Type'] = 'application/json';
  if (authToken) headers.Authorization = 'Bearer ' + authToken;
  const response = await fetch('/api' + path, {
    method,
    headers,
    ...(body != null ? {body: JSON.stringify(body)} : {}),
  });
  if (!response.headers.get('content-type')?.includes('application/json')) {
    throw new Error('The API is unavailable. Try again shortly.');
  }
  const data = await response.json();
  if (!response.ok) throw new Error(data.error || 'Request failed');
  return data;
}
async function run(f){try{await f();M('Success')}catch(e){M(e.message)}}async function load(t=token){R(await api('/products','GET',null,t))}
return <main><h1>Inventory Management System</h1><p>{msg}</p>{!token?<><input placeholder="Email" value={email} onChange={e=>E(e.target.value)}/><input type="password" placeholder="Password" value={password} onChange={e=>P(e.target.value)}/><button onClick={()=>run(()=>api('/register','POST',{email,password}))}>Register</button><button onClick={()=>run(async()=>{const d=await api('/login','POST',{email,password});T(d.token);await load(d.token)})}>Login</button></>:<><button onClick={()=>{T('');R([]);F(empty);I('')}}>Logout</button><h2>Product editor</h2>{Object.keys(empty).map(k=><label key={k}>{k}<input type={['quantity','price'].includes(k)?'number':'text'} value={form[k]} onChange={e=>F({...form,[k]:['quantity','price'].includes(k)?Number(e.target.value):e.target.value})}/></label>)}<button onClick={()=>run(async()=>{await api('/products'+(id?'/'+id:''),id?'PUT':'POST',form);I('');F(empty);await load()})}>{id?'Update':'Add'}</button><h2>Products</h2><input placeholder="Search" value={search} onChange={e=>S(e.target.value)}/><table><thead><tr>{Object.keys(empty).map(k=><th key={k}>{k}</th>)}<th>Actions</th></tr></thead><tbody>{rows.filter(x=>(x.name||'').toLowerCase().includes(search.toLowerCase())).map(x=><tr key={x._id}>{Object.keys(empty).map(k=><td key={k}>{x[k]}</td>)}<td><button onClick={()=>{I(x._id);F(Object.fromEntries(Object.keys(empty).map(k=>[k,x[k]??empty[k]])))}}>Edit</button><button onClick={()=>run(async()=>{await api('/products/'+x._id,'DELETE');await load()})}>Delete</button></td></tr>)}</tbody></table></>}</main>}createRoot(document.getElementById('root')).render(<App/>);

import express from 'express';import mongoose from 'mongoose';import bcrypt from 'bcryptjs';import jwt from 'jsonwebtoken';import helmet from 'helmet';import 'dotenv/config';import cors from 'cors';
const app=express();
app.disable("x-powered-by");app.use(helmet({strictTransportSecurity:false,contentSecurityPolicy:{directives:{"upgrade-insecure-requests":null}}}));app.use((req,res,next)=>{res.set("Permissions-Policy","camera=(), microphone=(), geolocation=()");next()});
app.use(cors({origin:process.env.FRONTEND_ORIGIN||"http://127.0.0.1:5173"}));app.use(express.json());if(!process.env.JWT_SECRET||!process.env.MONGO_URI)throw Error('Configure .env');
const User=mongoose.model('User',new mongoose.Schema({email:{type:String,unique:true},password:String}));
const Product=mongoose.model('Product',new mongoose.Schema({name:String,sku:String,category:String,supplier:String,quantity:Number,price:Number,createdBy:mongoose.Schema.Types.ObjectId},{timestamps:true}));
const wrap=f=>(req,res,next)=>Promise.resolve(f(req,res,next)).catch(next);
function auth(req,res,next){try{req.user=jwt.verify(req.headers.authorization?.split(' ')[1],process.env.JWT_SECRET,{algorithms:['HS256']}).sub;next()}catch{res.status(401).json({error:'Unauthorized'})}}
function fields(b){if(!b||typeof b!=='object')throw Object.assign(Error('Invalid fields'),{status:400});for(const k of ['name','sku','category','supplier'])if(typeof b[k]!=='string'||!b[k].trim())throw Object.assign(Error('Invalid fields'),{status:400});if(!Number.isInteger(b.quantity)||b.quantity<0||typeof b.price!=='number'||!Number.isFinite(b.price)||b.price<0)throw Object.assign(Error('Invalid fields'),{status:400});return {name:b.name,sku:b.sku,category:b.category,supplier:b.supplier,quantity:b.quantity,price:b.price}}
app.post('/api/register',wrap(async(req,res)=>{const {email,password}=req.body;if(typeof email!=='string'||!email.includes('@')||typeof password!=='string'||password.length<8)return res.status(400).json({error:'Invalid registration'});await User.create({email,password:await bcrypt.hash(password,12)});res.status(201).json({ok:true})}));
app.post('/api/login',wrap(async(req,res)=>{const {email,password}=req.body;if(typeof email!=='string'||typeof password!=='string')return res.status(400).json({error:'Invalid login'});const u=await User.findOne({email});if(!u||!await bcrypt.compare(password,u.password))return res.status(401).json({error:'Invalid login'});res.json({token:jwt.sign({sub:String(u._id)},process.env.JWT_SECRET,{expiresIn:'1h',algorithm:'HS256'})})}));
app.get('/api/health',(req,res)=>res.json({status:'ok'}));
app.get('/api/products',auth,wrap(async(req,res)=>res.json(await Product.find({createdBy:req.user}))));
app.post('/api/products',auth,wrap(async(req,res)=>res.status(201).json(await Product.create({...fields(req.body),createdBy:req.user}))));
app.get('/api/products/:id',auth,wrap(async(req,res)=>{const x=await Product.findOne({_id:req.params.id,createdBy:req.user});if(!x)return res.status(404).json({error:'Not found'});res.json(x)}));
app.put('/api/products/:id',auth,wrap(async(req,res)=>{const x=await Product.findOneAndUpdate({_id:req.params.id,createdBy:req.user},fields(req.body),{new:true,runValidators:true});if(!x)return res.status(404).json({error:'Not found'});res.json(x)}));
app.delete('/api/products/:id',auth,wrap(async(req,res)=>{const x=await Product.findOneAndDelete({_id:req.params.id,createdBy:req.user});if(!x)return res.status(404).json({error:'Not found'});res.json({ok:true})}));
app.use((err,req,res,next)=>res.status(err.status||500).json({error:err.status===400?"Invalid fields":"Request failed"}));
await mongoose.connect(process.env.MONGO_URI);app.listen(Number(process.env.PORT||5000),process.env.HOST||"127.0.0.1");

import crypto from 'node:crypto';import jwt from 'jsonwebtoken';
export function demo(value,token){return [crypto.createHash('sha256').update(value).digest('hex'),jwt.verify(token,process.env.JWT_SECRET,{algorithms:['HS256']}),crypto.randomBytes(16).toString('hex'),jwt.sign({demo:true},process.env.JWT_SECRET)]; }

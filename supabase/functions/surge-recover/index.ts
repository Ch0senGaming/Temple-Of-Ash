import { createClient } from "npm:@supabase/supabase-js@2.57.4";
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: {persistSession:false, autoRefreshToken:false}
});
const cors = {
  "Access-Control-Allow-Origin":"https://ch0sengaming.github.io",
  "Access-Control-Allow-Headers":"apikey, authorization, content-type, x-client-info",
  "Access-Control-Allow-Methods":"POST, OPTIONS",
  "Cache-Control":"no-store"
};
const reply = (state:string,status=200)=>Response.json({state},{headers:cors,status});
Deno.serve(async req=>{
  if(req.method==="OPTIONS")return new Response(null,{headers:cors});
  if(req.method!=="POST"||req.headers.get("origin")!==cors["Access-Control-Allow-Origin"]||
     !req.headers.get("content-type")?.startsWith("application/json"))return reply("invalid",403);
  try{
    const {username,code,password}=await req.json();
    const bytes=new TextEncoder();
    if(typeof username!=="string"||!/^(?!.*  )[A-Za-z0-9_][A-Za-z0-9_ ]{1,14}[A-Za-z0-9_]$/.test(username)||
       typeof code!=="string"||!/^[0-9A-F]{32}$/.test(code)||
       typeof password!=="string"||password.length<10||bytes.encode(password).length>72)
      return reply("invalid",400);
    const hash=await crypto.subtle.digest("SHA-256",bytes.encode(code));
    const fingerprint=Array.from(new Uint8Array(hash),x=>x.toString(16).padStart(2,"0")).join("");
    const {data,error}=await admin.rpc("surge_consume_key",{player:username,fingerprint});
    if(error)return reply("unavailable",503);
    if(!data)return reply("invalid",400);
    const update=await admin.auth.admin.updateUserById(data,{password});
    return update.error?reply("consumed",409):reply("updated");
  }catch{return reply("unavailable",503)}
});

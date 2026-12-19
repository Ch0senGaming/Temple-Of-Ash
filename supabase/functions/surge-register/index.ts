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
    const {username,password}=await req.json();
    if(typeof username!=="string"||!/^(?!.*  )[A-Za-z0-9_][A-Za-z0-9_ ]{1,14}[A-Za-z0-9_]$/.test(username)||
       typeof password!=="string"||password.length<10||new TextEncoder().encode(password).length>72)return reply("invalid",400);
    const {data,error}=await admin.rpc("surge_signup_slot");
    if(error||!data)return reply("busy",429);
    // Internal identifier only. Never accept a real email or permissions from the caller.
    const result=await admin.auth.admin.createUser({
      email:username.toLowerCase().replaceAll(" ","-")+"@players.surge.invalid",email_confirm:true,password,
      app_metadata:{surge_handle:username}
    });
    if(result.error)return result.error.status===422||result.error.code==="email_exists"?reply("taken",409):reply("failed",503);
    return reply("created");
  }catch{return reply("failed",400)}
});

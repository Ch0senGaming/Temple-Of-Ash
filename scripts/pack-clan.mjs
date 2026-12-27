// Lossless release container for the seven sheets that load together.
// Usage: node scripts/pack-clan.mjs <directory-of-source-sheets> <new-output-path>
import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
const [source,target]=process.argv.slice(2);
if(!source||!target)throw Error('Supply a source directory and a new output path.');
const roles=['grunt','guard','rusher','gunner','assassin','brute','sorcerer'];
const frames=roles.map(role=>{
  const bytes=readFileSync(join(source,'clan-'+role+'.webp'));
  if(bytes.toString('ascii',0,4)!=='RIFF'||bytes.toString('ascii',8,12)!=='WEBP'||
     bytes.readUInt32LE(4)+8!==bytes.length)throw Error('Invalid sheet for '+role);
  return bytes;
});
const meta=Buffer.from(JSON.stringify({version:1,rights:'© 2026 CHOS3N GAMING. All rights reserved.',
  sizes:Object.fromEntries(roles.map((id,i)=>[id,frames[i].length]))}));
const header=Buffer.from('CPS1    ');
header.writeUInt32LE(meta.length,4);
const pack=Buffer.concat([header,meta,...frames]);
writeFileSync(target,pack,{flag:'wx'});
console.log('sha384-'+createHash('sha384').update(pack).digest('base64'));

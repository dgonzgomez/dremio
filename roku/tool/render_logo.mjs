import fs from 'node:fs';
import {createHash} from 'node:crypto';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {Resvg} from '@resvg/resvg-js';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const svg=fs.readFileSync(path.join(root,'../assets/dremio-mark.svg'),'utf8');
const rendered=new Resvg(svg,{fitTo:{mode:'height',value:112}}).render().asPng();
fs.writeFileSync(path.join(root,'src/images/logo.png'),rendered);

const cachePath=path.join(root,'.asset-cache.json');
let assetCache={};try{assetCache=JSON.parse(fs.readFileSync(cachePath,'utf8'));}catch{}
function asset(name, body, width, height) {
  const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">${body}</svg>`;
  const hash=createHash('sha256').update(svg+String((name.startsWith('pills/')||name==='splash.png')?1.5:3)).digest('hex');
  const output=path.join(root,'src/images',name);
  if(assetCache[name]?.source===hash&&fs.existsSync(output)&&assetCache[name].output===createHash('sha256').update(fs.readFileSync(output)).digest('hex')) return;
  fs.writeFileSync(output,new Resvg(svg,{fitTo:{mode:'width',value:width*((name.startsWith('pills/')||name==='splash.png')?1.5:3)}}).render().asPng());
  assetCache[name]={source:hash,output:createHash('sha256').update(fs.readFileSync(output)).digest('hex')};
}
asset('circle.png','<circle cx="23" cy="23" r="23" fill="white"/>',46,46);
for (const [name,w,h] of [['poster-corners.png',150,222],['wide-corners.png',240,135]]) {
  asset(name,`<path fill="#070c09" fill-rule="evenodd" d="M0 0H${w}V${h}H0Z M8 0H${w-8}Q${w} 0 ${w} 8V${h-8}Q${w} ${h} ${w-8} ${h}H8Q0 ${h} 0 ${h-8}V8Q0 0 8 0Z"/>`,w,h);
}

const material=path.join(root,'tool/material-icons');
for (const [name,code] of Object.entries(JSON.parse(fs.readFileSync(path.join(material,'icons.json'),'utf8')))) {
  const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48"><text x="0" y="48" font-family="Material Icons" font-size="48" fill="white">${String.fromCodePoint(code)}</text></svg>`;
  const png=new Resvg(svg,{font:{loadSystemFonts:false,fontFiles:[path.join(material,'MaterialIcons-Regular.otf')]},fitTo:{mode:'width',value:144}}).render().asPng();
  fs.writeFileSync(path.join(root,'src/images',name+'.png'),png);
}
for (const [name,code] of Object.entries(JSON.parse(fs.readFileSync(path.join(material,'icons.json'),'utf8')))) {
  for (const [state,bg,fg] of [['normal','#202b23','#f4f8f1'],['focused','#d5ff91','#070c09'],['primary','#bdff59','#070c09']]) {
    const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="46" height="46"><circle cx="23" cy="23" r="23" fill="${bg}"/><text x="11" y="35" font-family="Material Icons" font-size="24" fill="${fg}">${String.fromCodePoint(code)}</text></svg>`;
    fs.writeFileSync(path.join(root,'src/images',`button-${name}-${state}.png`),new Resvg(svg,{font:{loadSystemFonts:false,fontFiles:[path.join(material,'MaterialIcons-Regular.otf')]},fitTo:{mode:'width',value:138}}).render().asPng());
  }
  const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48"><text x="0" y="48" font-family="Material Icons" font-size="48" fill="#070c09">${String.fromCodePoint(code)}</text></svg>`;
  fs.writeFileSync(path.join(root,'src/images',name+'-ink.png'),new Resvg(svg,{font:{loadSystemFonts:false,fontFiles:[path.join(material,'MaterialIcons-Regular.otf')]},fitTo:{mode:'width',value:144}}).render().asPng());
}
for (const [name,w] of [['nav-open.png',188],['nav-closed.png',52]]) {
  asset(name,`<defs><clipPath id="clip"><rect width="${w}" height="34" rx="14"/></clipPath><linearGradient id="beam" x2="0" y2="1"><stop stop-color="#e9ffc8" stop-opacity=".4"/><stop offset=".6" stop-color="#bdff59" stop-opacity=".15"/><stop offset="1" stop-color="#bdff59" stop-opacity="0"/></linearGradient></defs><g clip-path="url(#clip)"><rect width="${w}" height="34" fill="#bdff59" fill-opacity=".14"/><path d="M${w*.38} 0H${w*.62}L${w} 34H0Z" fill="url(#beam)"/></g>`,w,34);
}
asset('loading-panel.png','<rect width="124" height="112" rx="24" fill="#070c09" fill-opacity=".9"/>',124,112);
asset('spinner.png','<defs><linearGradient id="g"><stop stop-color="#bdff59" stop-opacity="0"/><stop offset="1" stop-color="#bdff59"/></linearGradient></defs><path d="M22 3A19 19 0 1 1 3 22" fill="none" stroke="url(#g)" stroke-width="3.5" stroke-linecap="round"/>',44,44);
asset('sheet-top.png','<path fill="#101a13" d="M28 0H612Q640 0 640 28V56H0V28Q0 0 28 0Z"/>',640,56);
asset('sheet-bottom.png','<path fill="#101a13" d="M0 0H640V28Q640 56 612 56H28Q0 56 0 28Z"/>',640,56);
if(!fs.existsSync(path.join(root,'src/data/font-metrics.json'))) {
const metrics={};
for (const weight of ['Regular','Medium']) {
  const font=path.join(root,'src/fonts',`Roboto-${weight}.ttf`);
  const escape=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
  const measure=s=>new Resvg(`<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="200"><text x="0" y="120" font-family="Roboto" font-size="100" font-weight="${weight==='Medium'?500:400}">${escape(s)}</text></svg>`,{font:{fontFiles:[font],loadSystemFonts:false}}).innerBBox()?.width??0;
  const table={};
  for(let c=33;c<256;c++) { const ch=String.fromCharCode(c);table[c]=Math.round((measure(ch+ch)-measure(ch))*100)/100; }
  table[32]=Math.round((measure('a a')-measure('aa'))*100)/100;metrics[weight.toLowerCase()]=table;
}
fs.writeFileSync(path.join(root,'src/data/font-metrics.json'),JSON.stringify(metrics));

}

asset('avatar-cover.png','<path fill="#070c09" fill-rule="evenodd" d="M0 0H36V36H0Z M36 18A18 18 0 1 0 0 18A18 18 0 1 0 36 18Z"/>',36,36);

asset('pill-left.png','<path fill="white" d="M23 0A23 23 0 0 0 23 46Z"/>',23,46);
asset('pill-right.png','<path fill="white" d="M0 0A23 23 0 0 1 0 46Z"/>',23,46);

asset('avatar-nav-cover.png','<path fill="#0b140e" fill-rule="evenodd" d="M0 0H36V36H0Z M36 18A18 18 0 1 0 0 18A18 18 0 1 0 36 18Z"/>',36,36);
const markBody=svg.slice(svg.indexOf('>',svg.indexOf('<svg'))+1,svg.lastIndexOf('</svg>'));
asset('splash.png',`<rect width="1280" height="720" fill="#070c09"/><ellipse cx="640" cy="405" rx="15" ry="2.7" fill="#bdff59" fill-opacity=".2"/><g transform="translate(604 306) scale(1.5)">${markBody}</g>`,1280,720);

fs.mkdirSync(path.join(root,'src/images/pills'),{recursive:true});
for(let w=46;w<=760;w+=2) {
 const body=`<rect width="${w}" height="46" rx="23" fill="white"/>`;
 asset(`pills/${w}.png`,body,w,46);
}
asset('poster-mask.png','<rect width="150" height="222" rx="8" fill="white"/>',150,222);
asset('wide-mask.png','<rect width="244.5" height="137.53125" rx="8" fill="white"/>',244.5,137.53125);

asset('glow.png','<defs><radialGradient id="g"><stop stop-color="#bdff59" stop-opacity=".28"/><stop offset=".45" stop-color="#bdff59" stop-opacity=".13"/><stop offset="1" stop-color="#bdff59" stop-opacity="0"/></radialGradient></defs><ellipse cx="83" cy="16" rx="83" ry="16" fill="url(#g)"/>',166,32);

fs.writeFileSync(cachePath,JSON.stringify(assetCache));

// Current Roku Home artwork is 4:3, independent of the app's HD scene resolution.
// Preserve the Slate rail banner's native proportions and center its visible artwork.
const railBanner=fs.readFileSync(path.join(root,'../android/app/src/main/res/drawable-nodpi/dremio_banner.png')).toString('base64');
for(const [name,width,height] of [['menu-icon-hd.png',290,218],['menu-icon-fhd.png',540,405]]) {
 const iconSvg=`<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="${width}" height="${height}" viewBox="0 0 540 405"><rect width="540" height="405" fill="#070c09"/><image x="-23.2" y="53.6" width="540" height="303.75" preserveAspectRatio="xMidYMid meet" xlink:href="data:image/png;base64,${railBanner}"/></svg>`;
 fs.writeFileSync(path.join(root,'src/images',name),new Resvg(iconSvg).render().asPng());
}

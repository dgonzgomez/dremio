import assert from 'node:assert/strict';
import {test, before} from 'node:test';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import brs from 'brs';
import jsQR from 'jsqr';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
let fixture;
before(async()=>{
  let out='',err='';
  await brs.execute(['common','storage','streams','network','artwork','random','recommendations','catalog','social','navigation','qrcode'].map(x=>path.join(root,'src/source/lib',x+'.brs')).concat(path.join(root,'test/fixtures.brs')),{
    root:path.join(root,'src'),stdout:{write(s){out+=s;}},stderr:{write(s){err+=s;}},componentDirs:[]
  });
  const result=out.split('\n').find(x=>x.startsWith('RESULT:'));
  assert.ok(result,`BrightScript failed:\n${err}\n${out}`);
  fixture=JSON.parse(result.slice(7));
});
test('native stream selection rejects non-HTTPS, duplicates, 4K at 1080p, and Dolby Vision',()=>{
  assert.equal(fixture.normal.length,2); assert.ok(fixture.normal.every(x=>x.quality==='1080p'));
});
test('Data Saver favors a known small file and sanitizes source headers',()=>{
  assert.equal(fixture.saver[0].url,'https://media.example/small.mp4');
  assert.deepEqual(fixture.saver[0].headers,{Authorization:'test-only'});
});
test('default source comes first; hostile provider lookalikes are rejected',()=>{
  assert.deepEqual(fixture.sourceOrder,['comet','torrentio']);
  assert.equal(fixture.known,'torrentio');assert.equal(fixture.spoof,'');assert.equal(fixture.comet,'comet');assert.equal(fixture.invalidComet,'');
  assert.equal(fixture.streamManifest,true);assert.equal(fixture.onlyCatalog,false);
});
test('library toggle and exact episode progress retain identity',()=>{
  assert.equal(fixture.savedOnce,true);assert.equal(fixture.savedTwice,false);
  assert.equal(fixture.history.video,'tt123:1:3');assert.equal(fixture.retainedProgress.episode.name,'Second');assert.equal(fixture.retainedProgress.position,140);assert.equal(fixture.earlierProgress,140);
});
test('Letterboxd diary and blend match existing feature semantics',()=>{
  assert.equal(fixture.blend.match,100);assert.equal(fixture.blend.shared,3);assert.equal(fixture.blend.bothLoved.length,3);assert.equal(fixture.blend.forYou[0].tmdb,'4');
  assert.equal(fixture.diary[0].title,'Film & Title');assert.equal(fixture.diary[0].rating,4.5);
});
test('horizontal navigation clamps, Left opens sidebar, only vertical keys change rows',()=>{
  assert.deepEqual(fixture.rightEdge,{row:0,column:2,sidebar:false,header:false});
  assert.equal(fixture.leftEdge.sidebar,true);assert.equal(fixture.leftEdge.row,1);
  assert.deepEqual(fixture.down,{row:1,column:1,sidebar:false,header:false});
  assert.equal(fixture.upEdge.header,true);assert.equal(fixture.bottom.row,2);
});
function decode(matrix){
  const width=410, bytes=new Uint8ClampedArray(width*width*4).fill(255);
  for(let y=0;y<33;y++)for(let x=0;x<33;x++)if(matrix[y][x])for(let dy=0;dy<10;dy++)for(let dx=0;dx<10;dx++){
    const i=(((y+4)*10+dy)*width+(x+4)*10+dx)*4;bytes[i]=bytes[i+1]=bytes[i+2]=0;
  }
  return jsQR(bytes,width,width)?.data;
}
test('on-device QR encoder creates readable film and full-length profile URLs',()=>{
  assert.equal(decode(fixture.qr),'https://letterboxd.com/imdb/tt0137523/');
  assert.equal(decode(fixture.longQr),'https://letterboxd.com/abcdefghijklmnopqrstuvwxyz0123456789abcd/');
});

test('Lookback limits family films in general rows and Home interleaves movies/series',()=>{
  assert.ok(fixture.families<=2);
  assert.equal(fixture.combined[0].title,'Recommended for You');
  assert.deepEqual(fixture.combined[0].items.map(x=>x.id),['a','c','b','d']);
  assert.equal(fixture.mkv,'mkv');
});

test('Roku audio compatibility rejects unsupported DTS and keeps AAC sources',()=>{
 assert.deepEqual(fixture.audioChoices.map(x=>x.audioCodec),['aac']);
 assert.deepEqual(fixture.audioNames,['eac3','eac3','mat','aac']);
});

test('poster-grid arrows clamp at row ends and preserve vertical navigation',()=>{
 assert.equal(fixture.gridEdge.index,5);assert.equal(fixture.gridLeft.sidebar,true);
 assert.equal(fixture.gridDown.index,13);assert.equal(fixture.gridUp.header,true);
});

test('Lookback daily random matches Dart VM and preserves half-star ratings',()=>{
 const expected=[0.17402355280434467,0.5045905348993689,0.22426004198253635,0.05148047586995441,0.12361890028439437];
 fixture.randoms.forEach((value,index)=>assert.ok(Math.abs(value-expected[index])<1e-14,`${index}: ${value}`));
 assert.equal(fixture.stars,'★★★★½');
 assert.ok(fixture.wrapping>1);
});

test('Dart-compatible daily shuffles preserve large seeds and bounded indexes',()=>{
 const expected=[0.2788772522355727,0.47633826413854974,0.1956804243775141,0.3535263550405404,0.3800943454581961];
 fixture.largeRandoms.forEach((value,index)=>assert.ok(Math.abs(value-expected[index])<1e-14));
 assert.deepEqual(fixture.shuffleInts,[14,10,6,14,4,13,9,15,4,10]);
});

test('show controls become available before optional episode-description requests',async()=>{
  let out='',err='';
  await brs.execute([path.join(root,'src/components/DataTask.brs'),path.join(root,'test/detail-pipeline.brs')],{
    root:path.join(root,'src'),stdout:{write(s){out+=s;}},stderr:{write(s){err+=s;}},componentDirs:[]
  });
  const line=out.split('\n').find(x=>x.startsWith('RESULT:'));
  assert.ok(line,err+'\n'+out);
  const result=JSON.parse(line.slice(7));
  assert.equal(result.callsBeforeReady,0);
  assert.equal(result.ready.value.meta.videos[0].season,1);
  assert.equal(result.ready.value.meta.videos[0].id,'tt123:1:1');
  assert.equal(result.summaryCalls,1);
  assert.equal(result.enriched.value.meta.videos[0].overview,'Background description');
  assert.equal(result.enriched.token,result.ready.token);
});
test('episode enrichment skips movies, complete descriptions, empty shows, and already checked metadata',()=>{
  assert.deepEqual(fixture.needsSummaries,[true,false,false,false,false]);
});

test('the initial Home shelves contain movies and series before any network work',()=>{
 const rows=fixture.initialHome;
 assert.ok(rows.some(r=>r.title==='Popular Movies')&&rows.some(r=>r.title==='Popular Series'));
 assert.equal(rows.find(r=>r.title==='Popular Movies').items[0].id,'movie-one');
 assert.equal(rows.find(r=>r.title==='Popular Series').items[0].id,'show-one');
});

test('artwork sizes match their role while unknown image providers stay untouched',()=>{
 assert.deepEqual(fixture.artworkUrls,[
  'https://image.tmdb.org/t/p/w342/poster.jpg',
  'https://image.tmdb.org/t/p/w1280/banner.jpg',
  'https://episodes.metahub.space/tt123/1/1/w500.jpg',
  'https://custom.example/original/image.jpg',
  'https://episodes.metahub.space/tt123/1/1/w780.jpg'
 ]);
});
test('artwork preloading deduplicates, rejects private or hostile URLs, and caps speculative downloads',()=>{
 assert.equal(fixture.artworkPlan.length,12);
 assert.equal(new Set(fixture.artworkPlan).size,12);
 assert.ok(fixture.artworkPlan.every(u=>u.startsWith('https://image.tmdb.org/t/p/w342/')));
 assert.deepEqual(fixture.publicArtwork,[true,false,false,false,false]);
});

test('recommendation artwork eligibility rejects absent posters and known missing banners',()=>{
 assert.deepEqual(fixture.artworkEligibility,[false,false,true,false]);
});
test('Mexican Cinema draws from a broad collection of distinct Mexican production records',async()=>{
 const {readFile}=await import('node:fs/promises');
 const data=JSON.parse(await readFile(path.join(root,'src/data/mexican-cinema.json'),'utf8'));
 assert.ok(data.metas.length>100);
 assert.equal(new Set(data.metas.map(m=>m.id)).size,data.metas.length);
 assert.ok(data.metas.every(m=>m.country.includes('Mexico')&&m.poster));
});

test('Mexican Cinema daily picks match Dart, remain capped, and change with the calendar day',()=>{
 assert.deepEqual(fixture.mexicoDaily,['m40','m35','m44','m28','m8','m46','m45','m7','m18','m17','m2','m9','m42','m29','m16','m32','m24','m38','m13','m20']);
 assert.deepEqual(fixture.mexicoNext,['m41','m40','m10','m47','m3','m42','m18','m30','m16','m26','m12','m33','m2','m17','m5','m23','m48','m24','m1','m15']);
 assert.equal(fixture.mexicoDaily.length,20);
 assert.equal(new Set(fixture.mexicoDaily).size,20);
});

test('Roku recommendations, all hero selections, similar titles, and genre ordering match the actual Flutter Catalog',async()=>{
 const {readFile,mkdtemp,mkdir,copyFile,rm}=await import('node:fs/promises');
 const {tmpdir}=await import('node:os');
 const testRoot=await mkdtemp(path.join(tmpdir(),'dremio-recs-'));
 await mkdir(path.join(testRoot,'test'));
 await copyFile(path.join(root,'test/recommendation-input.json'),path.join(testRoot,'test/recommendation-input.json'));
 let out='',err='';
 await brs.execute(['common','storage','streams','artwork','random','recommendations','catalog'].map(x=>path.join(root,'src/source/lib',x+'.brs')).concat(path.join(root,'test/recommendation-fixtures.brs')),{
  root:testRoot,stdout:{write(s){out+=s;}},stderr:{write(s){err+=s;}},componentDirs:[]
 });
 const line=out.split('\n').find(x=>x.startsWith('RESULT:'));
 assert.ok(line,err+'\n'+out);
 await rm(testRoot,{recursive:true,force:true});
 const actual=JSON.parse(line.slice(7));
 const discovery=JSON.parse(out.split('\n').find(x=>x.startsWith('DISCOVERY:')).slice(10));
 assert.deepEqual(discovery.genres,[['tt1','hero'],['remake','sequel']]);
 assert.deepEqual(discovery.featured,['proven']);
 assert.deepEqual(discovery.displayed,Array.from({length:100},(_,i)=>'id-'+i));
 const expected=JSON.parse(await readFile(path.join(root,'test/recommendation-expected.json'),'utf8'));
 for(const key of Object.keys(expected))assert.deepEqual(actual[key]??actual[key.toLowerCase()],expected[key],key);
 const hash=out.split('\n').find(x=>x.startsWith('HASH:'));
 assert.deepEqual(JSON.parse(hash.slice(5)),[64591,13150,52947,1,31640]);
});

test('Roku search merges movie and show results by relevance and catalog rank', async () => {
  let out = '', err = '';
  await brs.execute([
    path.join(root, 'src/source/lib/common.brs'),
    path.join(root, 'src/source/lib/search.brs'),
    path.join(root, 'test/search-fixtures.brs'),
  ], {
    root: path.join(root, 'src'),
    stdout: {write(s) { out += s; }},
    stderr: {write(s) { err += s; }},
    componentDirs: [],
  });
  const line = out.split('\n').find(s => s.startsWith('SEARCH:'));
  assert.ok(line, err + '\n' + out);
  const {exact, prefix, partial, natural, plot} = JSON.parse(line.slice(7));
  assert.equal(exact[0].id, 'tt2575988');
  assert.deepEqual(exact.map(item => item.id).sort(), ['tt1', 'tt2', 'tt2575988', 'tt4']);
  assert.equal(prefix[0].id, 'tt2575988');
  assert.equal(partial[0].id, 'tt2575988');
  assert.equal(natural[0].id, 'tt2575988');
  assert.deepEqual(plot.map(item => item.id), ['tt2575988']);
});

test('Roku accepts clipboard link wrappers and preserves manifest query credentials for stream requests',()=>{
 assert.deepEqual(fixture.addonInputs,[
  'https://addon.debridio.com/test+only==/manifest.json','',
  'https://torrentio.strem.fun/test-only/manifest.json',
  'https://addon.debridio.com/test-only/manifest.json',
  'https://torrentio.strem.fun/test-only/manifest.json'
 ]);
 assert.equal(fixture.queryAddonId,'comet');
 assert.equal(fixture.addonQuery,'https://comet.example/config/stream/series/tt123%3A1%3A2.json?token=test-only&option=a%2Fb');
});

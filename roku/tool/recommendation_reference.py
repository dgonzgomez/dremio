#!/usr/bin/env python3
"""Generate a fixed-clock reference from the actual Flutter Catalog methods."""
import json, pathlib, re, subprocess, tempfile

root = pathlib.Path(__file__).resolve().parents[1]
source = (root.parent / 'lib/catalog.dart').read_text()

def method(signature):
    start = source.index('  ' + signature)
    line = source[start:source.index('\n', start)]
    if '=>' in line:
        return line
    opening = source.index('{', start)
    depth = 1
    for i in range(opening + 1, len(source)):
        depth += (source[i] == '{') - (source[i] == '}')
        if depth == 0:
            return source[start:i + 1]
    raise ValueError(signature)

signatures = ['void _index()', 'List<Meta> pool(', 'static List<Meta> mix(',
              'static double rating(', 'static int released(', 'double popularity(',
              'double jitter(', 'bool known(', 'bool theatrical(', 'List<Meta> ranked(',
              'List<Meta> similar(', 'static List<Meta> wide(', 'List<Meta> heroes(',
              'List<String> genreRows(']
methods = '\n'.join(method(s) for s in signatures).replace('DateTime.now()', '_now')
constants = source[source.index('const movieGenres'):source.index('const _mdbLists')]
harness = r'''
import 'dart:convert';
import 'dart:io';
typedef Meta = Map<String,dynamic>;
String str(Meta m,String key) => '${m[key]??''}';
List<String> genres(Meta m) => (m['genres'] as List).cast<String>();
class Profile {
  Profile(this.state,this.time);
  final Map state; final int time;
  bool saved(Meta m) => state['saved'].containsKey(m['id']);
  bool watched(Meta m) => state['history'].containsKey(m['id']);
  int now() => time*1000;
  int getInt(String key) => key.startsWith('nostreams:') ? ((state['noStreams'][key.substring(10)]??0) as num).toInt()*1000 : key.startsWith('genre:') ? ((state['genres'][key.substring(6)]??0) as num).toInt() : 0;
  int peakGenre() => (state['genres'] as Map).values.cast<int>().fold(0,(a,b)=>a>b?a:b);
  int affinity(Meta m) => genres(m).fold(0,(sum,g)=>sum+((state['genres'][g]??0) as int));
}
class Catalog {
  Catalog(Map data): _store=Profile(data['state'],data['clock']['now']), clock=data['clock'] {
    (data['catalogs'] as Map).forEach((key,value){_catalogs[key]=(value as List).map((m)=>Map<String,dynamic>.from(m)).toList();});
  }
  static late Catalog instance;
  final Profile _store; final Map clock;
  final Map<String,List<Meta>> _catalogs={};
  final _votes = <String,int>{};
  final Set<String> _known={},_streamingIds={};
  final Map<String,DateTime> _released={};
  int _indexed=-1, _version=1, _popularAt=-1;
  final Map<String,double> _popular={};
  int get year=>clock['year']; int get day=>clock['day'];
  DateTime get _now=>DateTime.fromMillisecondsSinceEpoch(clock['now']*1000,isUtc:true);
  List<Meta> catalog(String key)=>_catalogs[key]??[];
  bool hasArtwork(Meta m,{bool background=false})=>str(m,background?'background':'poster').isNotEmpty;
'''
tail = r'''
}
void main(List<String> args) {
 final data=jsonDecode(File(args[0]).readAsStringSync()) as Map;
 final c=Catalog(data); Catalog.instance=c; final pool=c.pool(null);
 List<String> ids(List<Meta> list)=>list.map((m)=>str(m,'id')).toList();
 print(jsonEncode({'ranked':ids(c.ranked(pool,'picksHome')),'home':ids(c.heroes(null)),
  'movies':ids(c.heroes('movie')),'series':ids(c.heroes('series')),
  'similar':ids(c.similar(Map<String,dynamic>.from(data['target']))),
  'movieGenres':c.genreRows('movie',4),'seriesGenres':c.genreRows('series',4)}));
}
'''
with tempfile.TemporaryDirectory(prefix='dremio-reference-') as directory:
    path = pathlib.Path(directory)/'reference.dart'
    policy = (root.parent/'lib/discovery.dart').read_text().split("import 'store.dart';",1)[1]
    harness = "import 'dart:math';\n" + harness.replace('class Profile {', policy+'\nclass Profile {')
    path.write_text(harness + methods + '\n' + tail)
    # Constants precede Catalog but may follow imports/helpers.
    path.write_text(path.read_text().replace('class Profile {', constants + '\nclass Profile {'))
    dart = '/opt/homebrew/share/flutter/bin/cache/dart-sdk/bin/dart'
    result = subprocess.run([dart,str(path),str(root/'test/recommendation-input.json')],check=True,capture_output=True,text=True)
    expected=json.loads(result.stdout)
    (root/'test/recommendation-expected.json').write_text(json.dumps(expected,indent=2)+'\n')
    print('Generated Flutter reference:', ', '.join(f'{k}={len(v)}' for k,v in expected.items()))

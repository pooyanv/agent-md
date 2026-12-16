from pathlib import Path
import base64, json, re, subprocess, sys

root=Path(__file__).resolve().parents[1]
assets=root/'Assets'
source=(root/'NativeFallback/ThemeStudio.inc').read_text()
names=source.split('- (NSArray<NSString *> *)builtInThemeNames {',1)[1]
titles=json.loads('['+names.split('return @[',1)[1].split('];',1)[0].replace('@"','"')+']')
assert len(titles)==21
# Colors from applyTheme, including its sidebar overrides. macOS uses the system colors at runtime.
chrome_rows=[
 ('f9f8f3','f9f8f3','75736a','185f53'),('23212a','23212a','d8d5e0','866c8d'),('181a15','181a15','a5a69b','e5ac82'),
 ('1e293b','1e293b','e2e8f0','38bdf8'),('2c2c2e','2c2c2e','f2f2f7','64a8ff'),('ffffff','f5f5f0','373632','28678c'),
 ('ffffff','ffffff','33363a','080808'),('ffffff','fcfbff','11111a','9580b9'),('fffefa','eeede7','252821','ac380e'),
 ('ffffff','f7f8fc','39445c','5b49c1'),('161f32','101725','e5e8f1','c0b5fa'),('ece5dd','f0f2f5','24352f','075e54'),
 ('ffffff','f6f5f4','37352f','5645d4'),('fafaf8','eceef2','252a35','34568c'),
 ('191e25','191e25','edf0f4','adcaff'),('f6eedb','f6eedb','392b22','843b30'),('fffcf3','fffcf3','181b20','154c79'),
 ('191c20','191c20','f6f2e8','bbdcff'),('e7f1f5','e7f1f5','142238','17223f'),('191a1c','191a1c','d1cdbf','8eaaff'),
 ('191919','202020','f0efed','2783de')]
chrome=[dict(zip(('toolbar','sidebar','chrome-ink','chrome-accent'),['#'+h.upper() for h in row])) for row in chrome_rows]
palette_src=(assets/'canvas-editor.js').read_text().split('  const shadeNames=',1)[1].split('  const shadeRamps=',1)[0]
palette=subprocess.check_output(['node','-e','const shadeNames='+palette_src+'console.log(JSON.stringify({shades:shadeNames,palette}));'],text=True)
# Embed the fonts used by the preview. Keep files offline without loading the rest of the app.
font_cache={}
def embed_css(text):
 def replace(match):
  name=match[1]
  path=assets/name
  if not path.is_file():return match[0]
  if name.startswith('icons/') and name!='icons/Phosphor.woff2':return 'url(about:blank)'
  if name not in font_cache:
   mime='image/svg+xml' if name.endswith('.svg') else 'font/woff2' if name.endswith('.woff2') else 'font/ttf'
   font_cache[name]='url("data:'+mime+';base64,'+base64.b64encode(path.read_bytes()).decode()+'")'
  return font_cache[name]
 return re.sub(r"url\(['\"]?([^)'\"]+)['\"]?\)",replace,text)
native=[]
native_docs=json.loads(Path(sys.argv[1]).read_text())
font_css=''
font_links=''
from html import escape
for variants in native_docs:
 views=[]
 for rendered in variants[:2]:
  css=rendered.split('<style>',1)[1].split('</style>',1)[0]
  font_rules=re.findall(r'@font-face\{[^{}]+\}',css)
  if not font_css:
   font_links=''.join(font_rules)
   font_css=embed_css(font_links)
  css=re.sub(r'@font-face\{[^{}]+\}','',css)
  body='<body'+rendered.split('<body',1)[1].split('</html>',1)[0]
  body=body.replace(" contenteditable='true'",'',1)
  body=body.replace('id="release-checklist"', 'id="table" class="studio-section"')
  body=body.replace('id="source-examples"', 'id="code" class="studio-section"')
  body=body.replace('id="callouts"', 'id="callouts" class="studio-section"')
  body=body.replace("class='md-callout md-callout-note'", "id='note' class='md-callout md-callout-note studio-section'")
  body=body.replace("class='md-callout md-callout-warning'", "id='warning' class='md-callout md-callout-warning studio-section'")
  body=body.replace('<p>Could you make', '<p class="question">Could you make').replace('<p>Lead with', '<p class="answer">Lead with')
  def highlight(match):
   pre=match[0]
   if '"reviewers"' not in pre:return pre
   for token,kind in [('"status"','key'),('"ready"','string'),('"reviewers"','key'),('3','number')]:
    pre=pre.replace(token,f'<span class="code-token-{kind}">{escape(token,quote=False)}</span>',1)
   return pre
  body=re.sub(r'<pre\b[^>]*>[\s\S]*?</pre>',highlight,body)
  views.append(dict(css=css,body=body))
 native.append(views)
workspace=(assets/'workspace.css').read_text()
un8=(assets/'un8.css').read_text()
template=(root/'Packaging/theme-studio-template.html').read_text()
template=template.replace("'Code header','.code-toolbar','background-color'", "'Code header','.code-wrap','--code-header'")
template=template.replace('.syntax-key','.code-token-key').replace('.syntax-string','.code-token-string').replace('.syntax-number','.code-token-number')
data=dict(titles=titles,chrome=chrome,light=[0,5,6,7,8,9,11,12,13,15,16,18],dark=[1,2,3,4,10,14,17,19,20],
 fontCSS=font_css,native=native,workspace=embed_css(workspace),un8=embed_css(un8),**json.loads(palette))
def write(path, values):
 payload=json.dumps(values,ensure_ascii=False,separators=(',',':')).replace('<','\\u003c')
 path.write_text(template.replace('/*DATA*/',payload))
write(root/'outputs/Agent MD Theme Studio.html', data)
write(assets/'theme-studio.html', dict(data,fontCSS=font_links,workspace=workspace,un8=un8))
roles=template.split('const color=',1)[1].split('const storage=',1)[0]
manifest=subprocess.check_output(['node','-e','const color='+roles+'console.log(JSON.stringify({groups,fonts,weights}));'],text=True)
(assets/'theme-studio-roles.json').write_text(manifest)

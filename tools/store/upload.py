"""Puts the store pictures of the named languages into App Store Connect. upload.py <look|keywords|upload|review|submit> <folder with one folder per language> <language ...>
It only adds: it deletes nothing, writes no texts but the keywords (mode keywords, from release/store), and leaves a language alone that already shows other pictures.
Mode review writes release/store/review.txt into the notes for App Review.
Only mode submit hands anything to Apple: the open version together with the one in-app purchase, and only when nothing else is in the way. A rejected submission takes no more items, so it is cancelled and both go into a new one."""
import hashlib, os, pathlib, re, sys, time
import jwt, requests
APP = '6851044841'; API = 'https://api.appstoreconnect.apple.com/v1'
EDITABLE = {'PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY'}
SETS = {'iphone-6.9': 'APP_IPHONE_67', 'ipad-13': 'APP_IPAD_PRO_3GEN_129'}            # Apple files 1320 x 2868 and 2064 x 2752 under these names
WIDE = {'APP_STORE_SEARCH_RESULTS_ASSET': 'search-results.jpg', 'PRODUCT_PAGE_HEADER_ASSET': '../header.png'}
mode, folder, *langs = sys.argv[1:]; folder = pathlib.Path(folder); assert mode in ('look', 'keywords', 'upload', 'review', 'submit')
body = re.sub(r'[^A-Za-z0-9+/=]', '', re.sub(r'-+\s*(BEGIN|END)[A-Z ]*-*', '', os.environ['P8'].replace('\\n', '\n')))
KEY = '-----BEGIN PRIVATE KEY-----\n' + '\n'.join(body[i:i + 64] for i in range(0, len(body), 64)) + '\n-----END PRIVATE KEY-----\n'
made = [0, '']; web = requests.Session(); bad = []

def token():
    if time.time() - made[0] > 600:
        now = int(time.time()); made[:] = now, jwt.encode({'iss': os.environ['ISSUER'].strip(), 'iat': now, 'exp': now + 1100, 'aud': 'appstoreconnect-v1'}, KEY, 'ES256', headers={'kid': os.environ['KEY_ID'].strip()})
    return made[1]

def call(method, path, data=None, tries=4):
    assert method in ('GET', 'POST', 'PATCH')
    for t in range(tries if method == 'GET' else 1):
        r = web.request(method, path if path.startswith('http') else API + path, headers={'Authorization': 'Bearer ' + token()}, json=data, timeout=60)
        if r.status_code < 500 and r.status_code != 429: break
        time.sleep(4 * (t + 1))
    if r.status_code >= 300: raise RuntimeError(f'{method} {path.split("?")[0]} {r.status_code}: ' + '; '.join(f"{e.get('code')} {e.get('detail')}" + ''.join(f"\n    {w}: {x.get('code')} {x.get('detail')}" for w, m in ((e.get('meta') or {}).get('associatedErrors') or {}).items() for x in m) for e in r.json().get('errors', [])))
    return r.json() if r.content else {}

def every(path):
    out = []
    while path: j = call('GET', path); out += j['data']; path = j.get('links', {}).get('next')
    return out

def send(operations, data):
    for o in operations:
        for t in range(4):
            r = requests.request(o['method'], o['url'], headers={h['name']: h['value'] for h in o['requestHeaders']}, data=data[o['offset']:o['offset'] + o['length']], timeout=120)
            if r.ok: break
            time.sleep(3 * (t + 1))
        r.raise_for_status()

def link(kind, id): return {'data': {'type': kind, 'id': id}}

def shots(place, lang, name):
    """the seven screenshots of one device, in the order of their file names"""
    files = sorted((folder / lang / name).glob('*.jpg')); assert len(files) == 7, (lang, name, len(files))
    sums = {hashlib.md5(f.read_bytes()).hexdigest(): f for f in files}; kind = SETS[name]
    group = next((s for s in every(f'/appStoreVersionLocalizations/{place}/appScreenshotSets?limit=50') if s['attributes']['screenshotDisplayType'] == kind), None)
    there = every(f"/appScreenshotSets/{group['id']}/appScreenshots?limit=50") if group else []
    have = {s['attributes'].get('sourceFileChecksum'): s['id'] for s in there}
    if set(have) - set(sums): print(f'{lang} {name}: {len(there)} other pictures there, left alone'); bad.append(f'{lang} {name}'); return
    if not group: group = call('POST', '/appScreenshotSets', {'data': {'type': 'appScreenshotSets', 'attributes': {'screenshotDisplayType': kind}, 'relationships': {'appStoreVersionLocalization': link('appStoreVersionLocalizations', place)}}})['data']
    for sum_, f in sums.items():
        if sum_ in have: continue
        data = f.read_bytes()
        s = call('POST', '/appScreenshots', {'data': {'type': 'appScreenshots', 'attributes': {'fileName': f.name, 'fileSize': len(data)}, 'relationships': {'appScreenshotSet': link('appScreenshotSets', group['id'])}}})['data']
        send(s['attributes']['uploadOperations'], data)
        call('PATCH', f"/appScreenshots/{s['id']}", {'data': {'type': 'appScreenshots', 'id': s['id'], 'attributes': {'uploaded': True, 'sourceFileChecksum': sum_}}}); have[sum_] = s['id']
    end = time.time() + 400
    while True:
        now = {s['id']: s['attributes'] for s in every(f"/appScreenshotSets/{group['id']}/appScreenshots?limit=50")}
        states = [now.get(i, {}).get('assetDeliveryState', {}) for i in have.values()]
        if all(s.get('state') in ('COMPLETE', 'FAILED') for s in states) or time.time() > end: break
        time.sleep(5)
    call('PATCH', f"/appScreenshotSets/{group['id']}/relationships/appScreenshots", {'data': [{'type': 'appScreenshots', 'id': have[s]} for s in sums]})
    names = [s['attributes']['fileName'] for s in every(f"/appScreenshotSets/{group['id']}/appScreenshots?limit=50")]
    fine = names == [f.name for f in files] and all(s.get('state') == 'COMPLETE' for s in states)
    print(f'{lang} {name}: {len(names)} pictures, ' + ('complete and in order' if fine else f'NOT RIGHT {names} {states}'))
    if not fine: bad.append(f'{lang} {name}')

def specs(kind):
    """the placement groups Apple allows for this kind of picture, each with the picture formats it takes"""
    policy = [p for f in REF.get('features') or [] if f['featureId'] == 'APP_STORE_VERSIONS' for p in f.get('placementPolicies') or [] if p['placementType'] == kind]
    allowed = {g for p in policy for l in p.get('groupLimits') or [] if (l.get('maxCount') or 0) > 0 for g in l.get('groupIds') or []}
    return {m['placementGroupId']: m.get('specs') or [] for t in REF.get('placementTypes') or [] if t['placementTypeId'] == kind for m in t.get('specMappings') or [] if m['placementGroupId'] in allowed}

library = {}
def wide(place, lang, kind):
    f = (folder / lang / WIDE[kind]).resolve(); there = {p['attributes']['placementGroup'] for p in every(f'/appStoreVersionLocalizations/{place}/placements') if p['attributes']['placementType'] == kind}
    if there: print(f'{lang} {kind}: already placed in {sorted(there)}, left alone'); return
    if f not in library:
        data = f.read_bytes(); shelf = call('GET', f'/apps/{APP}/assetLibrary')['data']['id']
        i = call('POST', '/appAssetLibraryImages', {'data': {'type': 'appAssetLibraryImages', 'attributes': {'fileName': f'{lang}-{f.name}' if lang in f.parts else f.name, 'fileSize': len(data), 'category': 'CREATIVE_ASSETS'}, 'relationships': {'assetLibrary': link('appAssetLibraries', shelf)}}})['data']
        send(i['attributes']['uploadOperations'], data)
        call('PATCH', f"/appAssetLibraryImages/{i['id']}", {'data': {'type': 'appAssetLibraryImages', 'id': i['id'], 'attributes': {'uploaded': True}}}); end = time.time() + 300
        while True:
            a = call('GET', f"/appAssetLibraryImages/{i['id']}")['data']['attributes']
            if a['state'] in ('PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW', 'WAITING_FOR_REVIEW', 'IN_REVIEW', 'ACCEPTED', 'APPROVED'): break
            if a['state'] in ('FAILED', 'REJECTED', 'ARCHIVED') or time.time() > end: raise RuntimeError(f"{f.name}: {a['state']} {a.get('stateDetails')}")
            time.sleep(3)
        library[f] = i['id'], a['specId']
    image, spec = library[f]; groups = [g for g, takes in specs(kind).items() if spec in takes]; assert len(groups) == 1, (kind, spec, specs(kind)); g = groups[0]
    call('POST', '/appAssetLibraryPlacements', {'data': {'type': 'appAssetLibraryPlacements', 'attributes': {'placementType': kind, 'placementGroup': g}, 'relationships': {'image': link('appAssetLibraryImages', image), 'appStoreVersionLocalization': link('appStoreVersionLocalizations', place)}}})
    print(f'{lang} {kind}: placed')

def contents(id):
    """what a submission holds: (kind, id, state) of every item"""
    j = every(f'/reviewSubmissions/{id}/items?include=appStoreVersion,inAppPurchaseVersion&limit=50')
    return [next(((k, (r.get('data') or {}).get('id')) for k, r in x.get('relationships', {}).items() if r.get('data')), ('other', None)) + (x['attributes'].get('state'),) for x in j]

def films(version): return [x['attributes'] for x in every(f"/appStoreReviewDetails/{call('GET', f'/appStoreVersions/' + version['id'] + '/appStoreReviewDetail')['data']['id']}/appStoreReviewAttachments?limit=20")]

def submit(version):
    b = call('GET', f"/appStoreVersions/{version['id']}/build")['data']['attributes']; assert b['processingState'] == 'VALID' and not b['expired'], b
    buy = every(f'/apps/{APP}/inAppPurchasesV2?limit=20'); assert len(buy) == 1 and buy[0]['attributes']['state'] in ('READY_TO_SUBMIT', 'DEVELOPER_ACTION_NEEDED'), [x['attributes']['state'] for x in buy]
    kinds = {'WAITING_FOR_REVIEW', 'IN_REVIEW', 'CANCELING', 'COMPLETING'}; subs = every(f'/apps/{APP}/reviewSubmissions?filter[platform]=IOS&limit=50')
    assert not [x for x in subs if x['attributes']['state'] in kinds], 'a submission is already on its way'
    old = [x for x in subs if x['attributes']['state'] == 'UNRESOLVED_ISSUES']
    if old:
        f = films(version); assert [a for a in f if (a.get('assetDeliveryState') or {}).get('state') == 'COMPLETE'], f'Apple asked for a recording and none is attached, nothing changed: {len(f)}'
        assert len(old) == 1 and [x[:2] for x in contents(old[0]['id'])] == [('appStoreVersion', version['id'])], 'the rejected submission holds something else'
        call('PATCH', f"/reviewSubmissions/{old[0]['id']}", {'data': {'type': 'reviewSubmissions', 'id': old[0]['id'], 'attributes': {'canceled': True}}}); end = time.time() + 240
        while True:
            now = call('GET', f"/reviewSubmissions/{old[0]['id']}")['data']['attributes']['state'], state(call('GET', f"/appStoreVersions/{version['id']}")['data'])
            if now[0] == 'COMPLETE' and now[1] in EDITABLE: break
            assert time.time() < end, f'still being cancelled, run again: {now}'
            time.sleep(6)
        print('the rejected submission is cancelled:', now)
    draft = [x for x in subs if x['attributes']['state'] == 'READY_FOR_REVIEW']; assert len(draft) < 2, 'several drafts'
    ivs = [x for x in every(f"{API.replace('/v1', '/v2')}/inAppPurchases/{buy[0]['id']}/versions") if x['attributes']['state'] in ('PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW')]; assert len(ivs) == 1, ivs
    want = {'appStoreVersion': version['id'], 'inAppPurchaseVersion': ivs[0]['id']}
    id = draft[0]['id'] if draft else None; have = contents(id) if id else []
    assert all(want.get(k) == i for k, i, _ in have), f'the draft holds something else: {have}'
    if not id: id = call('POST', '/reviewSubmissions', {'data': {'type': 'reviewSubmissions', 'attributes': {'platform': 'IOS'}, 'relationships': {'app': link('apps', APP)}}})['data']['id']
    for k, i in want.items():
        if k not in [x[0] for x in have]: call('POST', '/reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {'reviewSubmission': link('reviewSubmissions', id), k: link(k + 's', i)}}}); print('added', k)
    have = contents(id); print('in the draft:', have)
    assert sorted((k, i) for k, i, _ in have) == sorted(want.items()) and all(x[2] == 'READY_FOR_REVIEW' for x in have), 'not both in the draft, nothing sent'
    print('SENT:', call('PATCH', f'/reviewSubmissions/{id}', {'data': {'type': 'reviewSubmissions', 'id': id, 'attributes': {'submitted': True}}})['data']['attributes'])
    time.sleep(10); print('now:', call('GET', f'/reviewSubmissions/{id}')['data']['attributes'], contents(id), state(call('GET', f"/appStoreVersions/{version['id']}")['data']))

versions = every(f'/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=10')
state = lambda v: v['attributes'].get('appVersionState') or v['attributes'].get('appStoreState')
for v in versions: print('version', v['attributes']['versionString'], state(v))
open_ = [v for v in versions if state(v) in EDITABLE]
if not open_: sys.exit('no version that can be edited')
places = {p['attributes']['locale']: p for p in every(f"/appStoreVersions/{open_[0]['id']}/appStoreVersionLocalizations?limit=50")}
def texts(l, p, write=False):
    """what stands on the page against release/store/<language>.txt"""
    keys = ['NAME', 'SUBTITLE', 'KEYWORDS', 'PROMOTIONAL TEXT', 'DESCRIPTION']
    t = re.split(rf"^({'|'.join(keys)})\n", (pathlib.Path(__file__).parents[2] / f'release/store/{l}.txt').read_text(), flags=re.M)[1:]; t = {k: v.strip() for k, v in zip(t[::2], t[1::2])}
    a, n = p['attributes'], names.get(l, {}); on = {'NAME': n.get('name'), 'SUBTITLE': n.get('subtitle'), 'KEYWORDS': a.get('keywords'), 'PROMOTIONAL TEXT': a.get('promotionalText'), 'DESCRIPTION': a.get('description')}
    if write and on['KEYWORDS'] != t['KEYWORDS']: on['KEYWORDS'] = call('PATCH', f"/appStoreVersionLocalizations/{p['id']}", {'data': {'type': 'appStoreVersionLocalizations', 'id': p['id'], 'attributes': {'keywords': t['KEYWORDS']}}})['data']['attributes']['keywords']
    wrong = [k for k in keys if (on[k] or '').strip() != t[k]]
    print(l, '|', n.get('name'), '|', n.get('subtitle'))
    print(f'{l} texts:', f'DIFFERENT {wrong}' if wrong else 'exactly as in the file', '| privacy page', n.get('privacyPolicyUrl'), '| support', a.get('supportUrl'), '| marketing', a.get('marketingUrl'))
info = [i for i in every(f'/apps/{APP}/appInfos') if (i['attributes'].get('state') or i['attributes'].get('appStoreState')) in EDITABLE]
names = {x['attributes']['locale']: x['attributes'] for x in (every(f"/appInfos/{info[0]['id']}/appInfoLocalizations?limit=50") if info else [])}
for l, p in sorted(places.items()): texts(l, p, mode == 'keywords' and l in langs)
if mode == 'keywords': sys.exit()
REF = (every('/appAssetLibraryRefData') or [{}])[0].get('attributes', {})
if mode == 'look':
    for l, p in sorted(places.items()):
        sets = {s['attributes']['screenshotDisplayType']: len(every(f"/appScreenshotSets/{s['id']}/appScreenshots?limit=50")) for s in every(f"/appStoreVersionLocalizations/{p['id']}/appScreenshotSets?limit=50")}
        wides = [(x['attributes']['placementType'], x['attributes']['placementGroup']) for x in every(f"/appStoreVersionLocalizations/{p['id']}/placements")]
        print(l, 'screens', sets, 'wide', [w for w in wides if w[0] != 'APP_SCREENSHOT'])
    def ask(what, f):
        try: print(what, f())
        except Exception as e: print(what, 'cannot be read:', e)
    for u in ('https://cudlabs.com/bagsmith/privacy', 'https://cudlabs.com'):
        def page():
            r = requests.get(u, timeout=30); t = re.search(r'<title>(.*?)</title>', r.text, re.S)
            return r.status_code, r.url, t and t[1].strip(), 'names Bagsmith: ' + str('Bagsmith' in r.text)
        ask(u, page)
    v = open_[0]; one = lambda path: (call('GET', path).get('data') or {}).get('attributes') or {}
    ask('release:', lambda: {k: v['attributes'].get(k) for k in ('releaseType', 'copyright')})
    ask('build:', lambda: {k: one(f"/appStoreVersions/{v['id']}/build").get(k) for k in ('version', 'processingState', 'expired', 'usesNonExemptEncryption')})
    # only whether the contact is there, never what it says: this log is public
    ask('review contact:', lambda: {k: bool(x) for k, x in one(f"/appStoreVersions/{v['id']}/appStoreReviewDetail").items() if k.startswith('contact') or k in ('notes', 'demoAccountRequired')})
    ask('review attachments:', lambda: [((a.get('assetDeliveryState') or {}).get('state'), a.get('fileSize')) for a in films(v)])
    for i in info: ask('app info:', lambda: {k: x for k, x in i['attributes'].items() if 'ating' in k or k == 'state'})
    if info: ask('categories:', lambda: [((call('GET', f"/appInfos/{info[0]['id']}/{c}").get('data')) or {}).get('id') for c in ('primaryCategory', 'secondaryCategory')])
    for p in every(f'/apps/{APP}/inAppPurchasesV2?limit=20'):
        ask('purchase:', lambda: {k: p['attributes'].get(k) for k in ('productId', 'inAppPurchaseType', 'state', 'familySharable', 'reviewNote')})
        V2 = API.replace('/v1', '/v2')
        ask('  languages:', lambda: {x['attributes']['locale']: (x['attributes']['name'], x['attributes']['description'], x['attributes'].get('state')) for x in every(f"{V2}/inAppPurchases/{p['id']}/inAppPurchaseLocalizations?limit=50")})
        ask('  review picture:', lambda: (one(f"{V2}/inAppPurchases/{p['id']}/appStoreReviewScreenshot").get('assetDeliveryState') or {}).get('state'))
        def prices():
            j = call('GET', f"/inAppPurchasePriceSchedules/{p['id']}/manualPrices?include=inAppPurchasePricePoint,territory&limit=200")
            point = {x['id']: x['attributes']['customerPrice'] for x in j.get('included', []) if x['type'] == 'inAppPurchasePricePoints'}
            return {x['relationships']['territory']['data']['id']: point.get(x['relationships']['inAppPurchasePricePoint']['data']['id']) for x in j['data']}
        ask('  prices by hand:', prices)
        ask('  countries:', lambda: one(f"{V2}/inAppPurchases/{p['id']}/inAppPurchaseAvailability"))
        ask('  open in countries:', lambda: len(every(f"/inAppPurchaseAvailabilities/{call('GET', f'{V2}/inAppPurchases/' + p['id'] + '/inAppPurchaseAvailability')['data']['id']}/availableTerritories?limit=200")))
        ask('  versions:', lambda: [x['attributes'] for x in every(f"{V2}/inAppPurchases/{p['id']}/versions")])
    def app_price():
        j = call('GET', f"/appPriceSchedules/{call('GET', f'/apps/{APP}/appPriceSchedule')['data']['id']}/manualPrices?include=appPricePoint,territory&limit=200")
        return [(x['relationships']['territory']['data']['id'], next((y['attributes']['customerPrice'] for y in j.get('included', []) if y['id'] == x['relationships']['appPricePoint']['data']['id']), None)) for x in j['data']]
    ask('app price:', app_price)
    def app_open():
        a = call('GET', f'/apps/{APP}/appAvailabilityV2')['data']; t = every(f"{API.replace('/v1', '/v2')}/appAvailabilities/{a['id']}/territoryAvailabilities?limit=200")
        return f"{sum(bool(x['attributes'].get('available')) for x in t)} of {len(t)} countries", a['attributes']
    ask('app open in:', app_open)
    ask('content rights:', lambda: one(f'/apps/{APP}').get('contentRightsDeclaration'))
    ask('submissions:', lambda: [(x['attributes'], contents(x['id'])) for x in every(f'/apps/{APP}/reviewSubmissions?filter[platform]=IOS&limit=20')])
    sys.exit()
if mode == 'review':
    text = (pathlib.Path(__file__).parents[2] / 'release/store/review.txt').read_text().strip(); d = call('GET', f"/appStoreVersions/{open_[0]['id']}/appStoreReviewDetail")['data']
    now = call('PATCH', f"/appStoreReviewDetails/{d['id']}", {'data': {'type': 'appStoreReviewDetails', 'id': d['id'], 'attributes': {'notes': text}}})['data']['attributes']['notes']
    print('notes for App Review:', 'as in the file' if (now or '').strip() == text else 'DIFFERENT'); sys.exit()
if mode == 'submit': submit(open_[0]); sys.exit()
for l in langs:
    if l not in places: print(f'{l}: this language is not on the page yet'); bad.append(l); continue
    # a language without a folder of its own gets only the header, which is the same everywhere
    own = (folder / l).is_dir(); (folder / l).mkdir(exist_ok=True)
    for step in [lambda n=n: shots(places[l]['id'], l, n) for n in SETS if own] + [lambda k=k: wide(places[l]['id'], l, k) for k in WIDE if own or k == 'PRODUCT_PAGE_HEADER_ASSET']:
        try: step()
        except Exception as e: print(f'{l}: {e}'); bad.append(l)
sys.exit(f'not done: {bad}' if bad else 0)

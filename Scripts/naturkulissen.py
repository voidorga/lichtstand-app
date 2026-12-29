# Landschaften hinter den Tagesseiten, gerechnet aus Rauschen, ohne fremde Bilder. Braucht numpy und Pillow.
# Aufruf: naturkulissen.py <Zielordner> [Breite] [Name …]. Eine kleine Breite (z. B. 400) gibt schnell eine Vorschau.
import os, sys
import numpy as np
from PIL import Image, ImageFilter
F = np.float32
class Bild:
    """Rauschen und Farbe auf einer Fläche. Alle Maße in Tausendsteln der Breite, damit jede Größe gleich aussieht."""
    def __init__(s, w):
        s.w = w; s.k = w/1000; s.y, s.x = np.mgrid[0:w, 0:w].astype(F)/s.k
    def linie(s, step, seed, stufen=7, gain=.5):
        t = np.zeros(s.w, F); a = 1; n = 0; x = np.arange(s.w)/s.k
        for o in range(stufen):
            g = np.random.default_rng(seed+o*13).random(int(1000/step)+4); u = x/step+.37; i = u.astype(int); f = u-i
            t += a*(g[i]*(1-f)+g[i+1]*f); n += a; a *= gain; step /= 2.05
        return t/n
    def wolke(s, sy, sx, seed, stufen=6, gain=.5, grate=False):
        t = np.zeros((s.w, s.w), F); a = 1; n = 0
        for o in range(stufen):
            if min(sy, sx)*s.k < 1.5: break
            g = np.random.default_rng(seed+o).random((int(1000/sy)+4, int(1000/sx)+4)).astype(F)
            g = Image.fromarray(g).transform((s.w, s.w), Image.AFFINE, (1/(sx*s.k), 0, 1, 0, 1/(sy*s.k), 1), Image.BICUBIC)
            g = np.asarray(g, F); g = 1-abs(2*g-1) if grate else g
            t += a*g; n += a; a *= gain; sy /= 2; sx /= 2
        return t/n
    def lies(s, b, y, x):
        return b[np.clip(y*s.k, 0, s.w-1).astype(int), np.clip(x*s.k, 0, s.w-1).astype(int)]
    def verlauf(s, stufen):
        p = [q[0]*1000 for q in stufen]; c = np.array([farbe(q[1]) for q in stufen])
        return np.stack([np.interp(s.y[:, 0], p, c[:, i]) for i in range(3)], 1).astype(F)[:, None, :].repeat(s.w, 1)
def farbe(t): return np.array([int(t[i:i+2], 16) for i in (0, 2, 4)], F)
def weich(x, a, b): t = np.clip((x-a)/(b-a), 0, 1); return t*t*(3-2*t)
def misch(a, b, t): return a+(b-a)*np.asarray(t, F)[..., None]
def zwei(d, l, t): return farbe(d)+(farbe(l)-farbe(d))*t[..., None]

def ton(b, gamma, oben, unten, satt):
    """Dunkler und satter, damit weiße Schrift lesbar bleibt. `oben` gilt am oberen Rand, `unten` ab der Bildmitte."""
    b = 255*(np.clip(b, 0, 255)/255)**gamma*np.interp(np.arange(len(b))/len(b), [0, .30, .55], [oben, oben, unten])[:, None, None]
    grau = b.mean(2, keepdims=True); return np.clip(grau+(b-grau)*satt, 0, 255)

def himmel(s, p, img):
    sx, sy = p['sonne']; d = np.hypot(s.x-sx, (s.y-sy)*1.1)
    img = misch(img, farbe(p['schein']), np.exp(-(d/p.get('weite', 340))**1.3)*p['scheink'])
    c = s.lies(s.wolke(62, 330, p.get('wolken', 71), 7, .56), s.y+(s.wolke(60, 90, 90, 4)-.5)*34, s.x+(s.wolke(50, 70, 95, 4)-.5)*46)
    m = weich(c, .47, .76)*weich(s.y, 0, 110)*(1-weich(s.y, 330, 450)); lit = np.clip(.62+(np.roll(c, -max(1, int(14*s.k)), 0)-c)*2.6, 0, 1)
    img = misch(img, zwei(p['wolked'], p['wolkel'], lit), m*p['wolkek'])
    return img

def kette(s, p, img, i, n, lage, hoch, step, seed, mitte, see, spitz=0):
    """Eine Bergkette. Rinnen laufen den Hang hinab, das Licht kommt von der Sonne."""
    seite = 1 if p['sonne'][0] > 500 else -1; x = s.x[0]
    huelle = .5+.5*np.cos((x/1000-mitte)*np.pi*1.2)**2
    form = s.linie(step, seed, 8, p.get('rau', .47))
    if spitz: form = form*(1-spitz)+spitz*(1-abs(2*s.linie(step*.8, seed+3, 7, .43)-1))**1.7
    top = lage-hoch*form**1.25*huelle; tief = s.y-top[None, :]
    breit = np.convolve(np.pad(form, s.w//12, 'edge'), np.ones(s.w//12)/(s.w//12), 'same')[s.w//12:-(s.w//12)]
    fall = np.tanh(np.gradient(breit, x)*hoch*1.6)[None, :]   # Rinnen laufen vom Gipfel weg
    rel = s.lies(s.wolke(p.get('rinne', 100), 42, seed+7, 6, .56, True), s.y, s.x+tief*fall*.8)
    q = max(1, round(2.4*s.k)); hang = (np.roll(rel, -q, 1)-np.roll(rel, q, 1))*-seite
    gross = np.interp(x, x, np.gradient(s.linie(step, seed, 3, .47), x))*step*seite
    licht = np.clip(.44+hang*4.6+gross[None, :]*.55*np.exp(-np.maximum(tief, 0)/90)+(rel-.5)*.45, 0, 1)
    f = i/(n-1); col = zwei(p['felsd'][i], p['felsl'][i], licht)
    if p.get('schnee') and p['schnee'][i]:
        sn = weich(hoch*.40-tief+(rel-.5)*150, 0, 34); col = misch(col, zwei(p['schneed'], p['schneel'], licht), sn*p['schnee'][i])
    dunst = np.clip((1-f)*p['dunst']+weich(s.y, see-130, see)*(.62-.34*f)*p.get('talk', 1), 0, .93)
    return misch(img, misch(col, farbe(p['nebel']), dunst), weich(tief, 0, 1.5/max(s.k, .5)))

def ufer(s, p, img, see):
    r = np.random.default_rng(8); xs = s.x[0]; oben = np.full(s.w, see-1.6, F); x = -10.
    while x < 1010:
        h = r.uniform(9, 25)*(1+2.4*abs(x/1000-.47)**1.2); w = h*.2; t = np.clip(1-abs(xs-x)/w, 0, 1)
        oben = np.minimum(oben, np.where(t > 0, see-t*h*(1+.15*np.sin(t*h*1.6)), see)); x += r.uniform(2, 6)
    m = weich(s.y-oben[None, :], 0, 1.2/max(s.k, .5))*(s.y <= see)
    return misch(img, misch(np.broadcast_to(farbe(p['wald']), img.shape), farbe(p['nebel']), weich(s.y, see-45, see)*.35), m*.96)

def wasser(s, p, img, see, ruhe=1.0):
    dy = np.maximum(s.y-see, 0); w1 = s.wolke(5, 150, 1200, 3)-.5; w2 = s.wolke(26, 420, 1250, 4)-.5; a = 1+dy*.075
    ref = s.lies(img, see-dy*1.12+(w1*3.0+w2*5)*a*ruhe, s.x+(s.wolke(7, 90, 1300, 3)-.5)*a*1.4*ruhe)
    ref = misch(ref, farbe(p['wasser']), np.clip(.16+dy/1000*1.15-w2*.35, 0, .85))
    glanz = np.exp(-((s.x-p['sonne'][0])/(34+dy*.5))**2)*weich(w1+w2*.4, .02, .20)*np.exp(-dy/230); ref = misch(ref, farbe(p['schein']), glanz*p['glanz'])
    img = np.where((s.y > see)[..., None], ref, img); return misch(img, farbe(p['nebel']), np.exp(-((s.y-see)/4)**2)*.4)
def bank(s, p, img, y, breite, k): return misch(img, farbe(p['nebel']), np.exp(-((s.y-y)/breite)**2)*weich(s.wolke(40, 380, 900, 5), .33, .68)*k)

def kamm(s, i, lage, hoch, schwung, seed):
    """Weicher Kamm aus zwei langen Wellen und einem Hauch Unruhe."""
    x = s.x[0]/1000; r = np.random.default_rng(seed); a, b, c = r.random(3)*2*np.pi
    return lage-hoch*(.62*np.sin(x*schwung*np.pi+a)+.28*np.sin(x*schwung*2.3*np.pi+b)+.10*np.sin(x*schwung*5.1*np.pi+c))-(s.linie(260, seed, 3, .4)-.5)*hoch*.5
def duenen(s, p):
    """Dünen im Abendlicht: je Kamm eine helle Seite zur Sonne und eine Schattenseite mit weicher Grenze, dazwischen Dunst."""
    img = himmel(s, p, s.verlauf(p['himmel'])); x = s.x[0]; n = len(p['duenen'])
    for i, (lage, hoch, schwung, seed) in enumerate(p['duenen']):
        top = kamm(s, i, lage, hoch, schwung, seed); tief = s.y-top[None, :]; f = i/(n-1)
        # Die Grenze zwischen Licht und Schatten läuft vom Kamm schräg den Hang hinab.
        m = s.w//6; steil = np.convolve(np.pad(np.gradient(top, x), m, 'edge'), np.hanning(m)/np.hanning(m).sum(), 'same')[m:-m]
        grat = steil[np.clip((s.x+tief*.8)*s.k, 0, s.w-1).astype(int)]
        licht = weich(-grat, -.13, .17)*np.exp(-np.maximum(tief, 0)/(260+160*f))
        rippen = (s.lies(s.wolke(9, 220, seed+5, 3), s.y+tief*.25, s.x)-.5)*.10*f
        col = zwei(p['sandd'][i], p['sandl'][i], np.clip(licht+rippen+.10, 0, 1))
        col = misch(col, farbe(p['schein']), np.exp(-np.maximum(tief, 0)/7)*licht*.45)
        dunst = np.clip((1-f)*p['dunst']+weich(tief, 40, 190)*(.55-.35*f), 0, .92)
        img = misch(img, misch(col, farbe(p['nebel']), dunst), weich(tief, 0, (2.6-1.4*f)/max(s.k, .5)))
    return img
def tal(s, p):
    """Dunstiges Tal am Morgen: gestaffelte, bewaldete Hänge von beiden Seiten, unten ein stiller See."""
    see = 610; img = himmel(s, p, s.verlauf(p['himmel'])); n = len(p['haenge'])
    for i, (lage, hoch, seite, seed) in enumerate(p['haenge']):
        x = s.x[0]/1000; f = i/(n-1); weg = x if seite < 0 else 1-x
        form = np.exp(-(weg/(.62-.10*f))**2.0) if seite else .55+.45*np.cos((x-.45)*np.pi*1.1)**2
        rauh = s.linie(230, seed, 6, .45)-.5; wald = (s.linie(26, seed+4, 3, .5)-.5)*hoch*.07*f
        top = lage-hoch*(form+rauh*.42)-wald; tief = s.y-top[None, :]
        rel = s.wolke(70, 46, seed+7, 5, .55); licht = np.clip(.35+(rel-.5)*1.3+(.35 if seite < 0 else -.05)-np.maximum(tief, 0)/hoch*.35, 0, 1)
        col = zwei(p['hangd'][i], p['hangl'][i], licht)
        dunst = np.clip((1-f)**.8*p['dunst']+weich(s.y, see-210, see)*(.80-.25*f), 0, .94)
        img = misch(img, misch(col, farbe(p['nebel']), dunst), weich(tief, 0, (3.2-1.6*f)/max(s.k, .5)))
        img = bank(s, p, img, lage+hoch*.05, 40, .38*(1-f))
    return wasser(s, p, bank(s, p, img, see-22, 30, .75), see, .7)
def gipfel(s, p):
    """Blasse Schneeberge im Dunst: links und rechts hohe Flanken, in der Mitte offen für den Zeiger, unten Wasser."""
    see = 560; img = himmel(s, p, s.verlauf(p['himmel'])); n = len(p['gipfel']); x = s.x[0]
    for i, (lage, hoch, seite, seed) in enumerate(p['gipfel']):
        f = i/(n-1); weg = x/1000 if seite < 0 else 1-x/1000
        flanke = .30+.70*np.exp(-(weg/.42)**2) if seite else np.full(s.w, .62, F)
        zacken = 1-abs(2*s.linie(250, seed, 7, .46)-1); top = lage-hoch*flanke*(.35+.75*zacken); tief = s.y-top[None, :]
        # Vom Grat laufen Licht- und Schattenflächen schräg hinab, mal nach links, mal nach rechts.
        m = max(3, s.w//20); steil = np.convolve(np.pad(np.gradient(top, x), m, 'edge'), np.hanning(m)/np.hanning(m).sum(), 'same')[m:-m]
        quer = s.x+tief*.34+(s.wolke(210, 190, seed+3, 3, .45)-.5)*90
        licht = weich(steil[np.clip(quer*s.k, 0, s.w-1).astype(int)], -.38, .42); rel = s.wolke(64, 44, seed+7, 5, .56)
        schnee = weich(hoch*.62-tief+(rel-.5)*300, -20, 50)
        col = misch(zwei(p['felsd'], p['felsl'], licht), zwei(p['schneed'], p['schneel'], licht), schnee)
        dunst = np.clip((1-f)*p['dunst']+weich(s.y, see-190, see)*(.86-.2*f), 0, .95)
        img = misch(img, misch(col, farbe(p['nebel']), dunst), weich(tief, 0, (3.0-1.2*f)/max(s.k, .5)))
    return wasser(s, p, bank(s, p, img, see-26, 34, .85), see, .7)
def schleier(s, p):
    """Weiche Lichtbänder, nur hell und dunkel. Die App färbt sie."""
    b = np.zeros((s.w, s.w), F); r = np.random.default_rng(p['seed'])
    for i in range(p['baender']):
        mitte = 120+i*95+r.random()*40; a, c = r.random(2)*2*np.pi
        linie = mitte+70*np.sin(s.x/1000*np.pi*(1.1+.3*i)+a)+26*np.sin(s.x/1000*np.pi*3.1+c); d = s.y-linie
        falten = .80+.20*s.lies(s.wolke(900, 60, 31+i, 3, .5), s.y*.3, s.x+d*.25)
        b += np.where(d < 0, np.exp(-(d/46)**2), np.exp(-d/(150+30*i)))*falten*(.55-.05*i)*(.55+.45*np.sin(s.x/1000*np.pi*1.3+c))
    b = b/b.max(); return (255*b**1.15)[..., None].repeat(3, 2)

DUENEN = dict(ton=(1.12, .56, .66, 1.12), sonne=(690, 330), himmel=[(0, '4a7fb8'), (.14, '9a9cc4'), (.26, 'f09a92'), (.40, 'ffb377'), (1, 'f7b98a')], schein='ffc98a', scheink=1, weite=360, wolkel='ffe3c8', wolked='b0708c', wolkek=.6,
    duenen=[(400, 34, 1.5, 3), (450, 52, 1.1, 14), (530, 74, 1.25, 27), (650, 92, .95, 33), (800, 90, 1.2, 48)], sandd=['c79088', 'b8756c', '9c5650', '7d3f3c', '5b2c2e'], sandl=['f8cfa6', 'f9be88', 'f3a266', 'e6864a', 'c96a3a'], dunst=.55, nebel='f7c9a2')
TAL = dict(ton=(1.12, .52, .62, 1.12), sonne=(640, 330), himmel=[(0, '2f74c0'), (.16, '6fb0e2'), (.30, 'bfe0ea'), (.40, 'ffe0bd'), (1, 'f3e6c8')], schein='ffdcb0', scheink=.85, weite=360, wolkel='ffffff', wolked='9db9d2', wolkek=.6,
    haenge=[(420, 150, 0, 211), (470, 210, 1, 223), (520, 250, -1, 238), (580, 230, 1, 246), (625, 210, -1, 259)], hangd=['8fb0c8', '6d9cb4', '3d7691', '2a6272', '174652'], hangl=['c9dce0', 'b4d2cc', '8fc0a4', '74ab7c', '4f8a5c'], dunst=.74, nebel='dceef0', wasser='2f7f92', glanz=.9)
GIPFEL = dict(ton=(1.05, .47, .53, 1.25), sonne=(520, 350), himmel=[(0, '4f8ee0'), (.14, '93b4ee'), (.27, 'e6c3e4'), (.38, 'ffd3c8'), (1, 'f3d3dc')], schein='ffdccb', scheink=.7, weite=330, wolkel='ffffff', wolked='b6a4dc', wolkek=.5,
    gipfel=[(480, 230, 0, 305), (510, 330, 1, 318), (540, 350, -1, 327), (572, 190, 1, 344)], felsd='5f74bd', felsl='b9a9d8', schneed='93a6e2', schneel='ffeef0', dunst=.62, nebel='e9d6ee', wasser='6385d0', glanz=.7)
SCHLEIER = dict(ton=(1, 1, 1, 0), seed=4, baender=4)
def mond(s, img, x, y, r, licht):
    """Fast voller Mond mit dunklen Flecken, weichem Rand und Schein in zwei Weiten."""
    d = np.hypot(s.x-x, s.y-y)
    for weite, k in ((r*9, .30), (r*2.6, .34)): img = misch(img, farbe(licht), np.exp(-(d/weite)**1.15)*k)
    fleck = weich(s.wolke(r*.8, r*.9, 23, 4), .46, .68)*.30
    rund = np.sqrt(np.clip(1-(d/r)**2, 0, 1)); schatten = weich((s.x-x)*.80+(s.y-y)*.45, r*1.12, r*.35)
    flaeche = farbe('fbf6e8')*((.80+.20*rund)*(1-fleck)*(.42+.58*schatten))[..., None]
    return misch(img, flaeche, 1-weich(d, r-1.1, r+.5))

def sternhimmel(s, p, img, boden):
    """Milchstraße und Sterne vom hellen Punkt bis zum Staub. `ruhig` sind Stellen, an denen Text steht: dort nur feine Sterne."""
    quer = (s.x-p['band'][0])*.62+(s.y-p['band'][1])*.78+(s.wolke(190, 210, 31, 4)-.5)*120
    band = np.exp(-(quer/p['bandbreite'])**2); staub = s.wolke(60, 90, 37, 7, .66); riss = weich(s.wolke(70, 150, 43, 6, .55), .50, .70)*np.exp(-(quer/(p['bandbreite']*.42))**2)
    tief = 1-weich(s.y, boden-190, boden)
    img = misch(img, zwei(p['bandd'], p['bandl'], weich(staub, .36, .68)), band*(.30+.70*weich(staub, .34, .66))*(1-riss*.7)*tief*p['bandk'])
    r = np.random.default_rng(11); st = np.zeros((s.w, s.w, 3), F); ton = np.array([farbe(t) for t in ('ffffff', 'cfdcff', 'e6ecff', 'ffe9cf')])/255
    for n in range(p['sterne']):
        x, y = r.random()*1000, r.random()*boden; h = .10+.90*r.random()**7; c = ton[r.integers(4)]; w = r.random()
        q = band[min(int(y*s.k), s.w-1), min(int(x*s.k), s.w-1)]
        if w > .42+q*.6: continue
        fern = min(max(a-x, x-b, o-y, y-u) for a, b, o, u in p['ruhig']); h *= .16+.84*min(max(fern/45, 0), 1)
        h *= 1-weich(np.array(y), boden-230, boden); g = .52+1.0*h; a, b = y*s.k, x*s.k; m = max(2, int(np.ceil(g*s.k*(7 if h > .62 else 3))))
        i, j = int(a), int(b)
        if i < m or j < m or i >= s.w-m-1 or j >= s.w-m-1: continue
        yy, xx = np.mgrid[i-m:i+m+1, j-m:j+m+1]; e = np.hypot(yy-a, xx-b)/s.k
        f = np.exp(-(e/g)**2)*min(1, .16+h*1.45)*(min(1, (g*s.k/.75)**2))
        if h > .62: f = f+np.exp(-e/(g*2.1))*.20*h
        st[i-m:i+m+1, j-m:j+m+1] += f[..., None]*c
    return img+st*255*(1-img/255*.55)

def sternensee(s, p):
    """Nacht über dem See: oben Raum für Sterne, die Berge tief hinter dem Ring, der Mond frei über dem Grat."""
    see = 505; mx, my, mr = p['mond']; q = dict(p, sonne=(mx, my), wolkek=0); img = s.verlauf(p['himmel'])
    img = sternhimmel(s, p, img, see-20)
    c = s.wolke(26, 300, 91, 6, .56); m = weich(c, .52, .80)*weich(s.y, 230, 330)*(1-weich(s.y, 420, 480))
    img = misch(img, farbe(p['wolkel']), m*p['schleier'])
    img = mond(s, img, mx, my, mr, p['schein'])
    for i, k in enumerate(p['ketten']): img = kette(s, q, img, i, len(p['ketten']), *k[:5], see, *k[5:])
    return wasser(s, q, ufer(s, q, bank(s, q, img, see-22, 22, .75), see), see, .8)

def sternenzelt(s, p):
    """Derselbe Himmel ohne Landschaft, für die Seiten rund um den Wecker."""
    return sternhimmel(s, p, s.verlauf(p['himmel']), 700)

# Zurück, Titel, Knöpfe rechts und Datum auf 375 bis 440 Punkt Breite, das Datum auch in großer Schrift (auf dem SE liegt es höher und teils daneben). Daneben werden die Sterne allmählich heller.
RUHIG = [(45, 235, 125, 240), (320, 650, 125, 260), (670, 955, 125, 240), (225, 750, 240, 425)]
STERNE = dict(ton=(1.04, 1.0, .92, 1.05), rau=.36, rinne=170, mond=(830, 352, 23), sterne=5200, ruhig=RUHIG,
    himmel=[(0, '070a20'), (.16, '101840'), (.32, '222f6a'), (.43, '465296'), (.51, '8580c2'), (1, '8580c2')], schein='d2d0ff', band=(250, 190), bandbreite=95, bandd='454590', bandl='bdb6f2', bandk=.36, wolkel='8f9dd4', schleier=.35,
    ketten=[(470, 175, 210, 411, .30, .62), (492, 150, 250, 431, .06, .55), (500, 105, 230, 462, .98, .3), (508, 62, 190, 493, .34)],
    felsd=['3a427f', '262f66', '141d42', '080d22'], felsl=['5d61a6', '474c8e', '222d59', '101736'], schnee=[.45, .35, 0, 0], schneel='98a6dc', schneed='4a5897', dunst=.62, nebel='6c6cb2', wald='060a1a', wasser='0f1738', glanz=.95)
ZELT = dict(STERNE, sterne=8200, bandk=.30, ruhig=[*RUHIG[:3], (60, 940, 240, 700)], himmel=[(0, '070a20'), (.2, '101840'), (.5, '222a62'), (1, '34397c')], band=(560, 330), bandbreite=130)
BILDER = dict(Landschaft=(tal, TAL), LandschaftNacht=(sternensee, STERNE), Sternenzelt=(sternenzelt, ZELT), LandschaftDuenen=(duenen, DUENEN), LandschaftGipfel=(gipfel, GIPFEL), Schleier=(schleier, SCHLEIER))
if __name__ == '__main__':
    ziel = sys.argv[1]; breite = int(sys.argv[2]) if len(sys.argv) > 2 else 1200; os.makedirs(ziel, exist_ok=True)
    for name in sys.argv[3:] or BILDER:
        malen, p = BILDER[name]; b = np.clip(malen(Bild(breite), p), 0, 255)
        b = ton(b, *p['ton'])
        b += np.random.default_rng(1).normal(0, .8, b.shape)   # gegen Streifen im Himmel
        im = Image.fromarray(np.clip(b, 0, 255).astype('uint8')); out = min(breite, 804)
        im.filter(ImageFilter.GaussianBlur(.5*breite/1200)).resize((out, out), Image.LANCZOS).save(f'{ziel}/{name}.jpg', quality=86)

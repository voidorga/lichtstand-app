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
    if p.get('nacht'):
        r = np.random.default_rng(5); st = np.zeros((s.w, s.w), F)
        for _ in range(300):
            x, y, h, g = r.random()*1000, r.random()*420, r.random()**2.4, r.uniform(.55, 1.15)
            st = _stern(s, st, x, y, h, g)
        img = img+(st*(1-m*.8))[..., None]*225
        img = misch(img, farbe('f3efe0'), 1-weich(d*1.0, 20, 22.5))
    return img
def _stern(s, st, x, y, h, g):
    a, b = int(y*s.k), int(x*s.k)
    if 2 < a < s.w-3 and 2 < b < s.w-3:
        yy, xx = np.mgrid[a-2:a+3, b-2:b+3]; st[a-2:a+3, b-2:b+3] += h*np.exp(-((yy-y*s.k)**2+(xx-x*s.k)**2)/(g*max(s.k, .6))**2)
    return st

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

def bergsee(s, p):
    see = 640; img = himmel(s, p, s.verlauf(p['himmel']))
    for i, k in enumerate([(480, 250, 250, 411, .66, .8), (530, 230, 300, 431, .16, .7), (572, 190, 260, 462, .90), (618, 130, 210, 493, .02)]): img = kette(s, p, img, i, 4, *k[:5], see, *k[5:])
    return wasser(s, p, ufer(s, p, bank(s, p, img, see-36, 36, .8), see), see)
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
        m = s.w//11; steil = np.convolve(np.pad(np.gradient(top, x), m, 'edge'), np.hanning(m)/np.hanning(m).sum(), 'same')[m:-m]
        grat = steil[np.clip((s.x+tief*.8)*s.k, 0, s.w-1).astype(int)]
        licht = weich(-grat, -.10, .20)*np.exp(-np.maximum(tief, 0)/(260+160*f))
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
def schleier(s, p):
    """Weiche Lichtbänder, nur hell und dunkel. Die App färbt sie."""
    b = np.zeros((s.w, s.w), F); r = np.random.default_rng(p['seed'])
    for i in range(p['baender']):
        mitte = 120+i*95+r.random()*40; a, c = r.random(2)*2*np.pi
        linie = mitte+70*np.sin(s.x/1000*np.pi*(1.1+.3*i)+a)+26*np.sin(s.x/1000*np.pi*3.1+c); d = s.y-linie
        falten = .80+.20*s.lies(s.wolke(900, 60, 31+i, 3, .5), s.y*.3, s.x+d*.25)
        b += np.where(d < 0, np.exp(-(d/46)**2), np.exp(-d/(150+30*i)))*falten*(.55-.05*i)*(.55+.45*np.sin(s.x/1000*np.pi*1.3+c))
    b = b/b.max(); return (255*b**1.15)[..., None].repeat(3, 2)

NACHT = dict(ton=(1.05, .78, 1.0, 1.0), nacht=True, sonne=(345, 190), himmel=[(0, '0d1230'), (.2, '182250'), (.38, '31417a'), (.5, '5264a0'), (1, '5264a0')], schein='b9c6ff', scheink=.42, weite=240, wolkel='8795c8', wolked='202a55', wolkek=.42,
    felsd=['36436f', '1f2950', '141c3c', '0b1128'], felsl=['7484b8', '53629a', '2f3d6e', '1c274e'], schnee=[.8, .85, .15, 0], schneel='b9c6f0', schneed='3f4d86', dunst=.40, nebel='53629c', wald='070c1d', wasser='131b3b', glanz=.75)
DUENEN = dict(ton=(1.12, .60, .80, 1.10), sonne=(690, 330), himmel=[(0, '4a7fb8'), (.14, '9a9cc4'), (.26, 'f09a92'), (.40, 'ffb377'), (1, 'f7b98a')], schein='ffc98a', scheink=1, weite=360, wolkel='ffe3c8', wolked='b0708c', wolkek=.6,
    duenen=[(400, 34, 1.5, 3), (450, 52, 1.1, 14), (530, 74, 1.25, 27), (650, 92, .95, 33), (800, 90, 1.2, 48)], sandd=['c79088', 'b8756c', '9c5650', '7d3f3c', '5b2c2e'], sandl=['f8cfa6', 'f9be88', 'f3a266', 'e6864a', 'c96a3a'], dunst=.55, nebel='f7c9a2')
TAL = dict(ton=(1.12, .60, .80, 1.10), sonne=(640, 330), himmel=[(0, '2f74c0'), (.16, '6fb0e2'), (.30, 'bfe0ea'), (.40, 'ffe0bd'), (1, 'f3e6c8')], schein='ffdcb0', scheink=.85, weite=360, wolkel='ffffff', wolked='9db9d2', wolkek=.6,
    haenge=[(420, 150, 0, 211), (470, 210, 1, 223), (520, 250, -1, 238), (580, 230, 1, 246), (625, 210, -1, 259)], hangd=['8fb0c8', '6d9cb4', '3d7691', '2a6272', '174652'], hangl=['c9dce0', 'b4d2cc', '8fc0a4', '74ab7c', '4f8a5c'], dunst=.74, nebel='dceef0', wasser='2f7f92', glanz=.9)
SCHLEIER = dict(ton=(1, 1, 1, 0), seed=4, baender=4)
BILDER = dict(Landschaft=(tal, TAL), LandschaftNacht=(bergsee, NACHT), LandschaftDuenen=(duenen, DUENEN), Schleier=(schleier, SCHLEIER))
if __name__ == '__main__':
    ziel = sys.argv[1]; breite = int(sys.argv[2]) if len(sys.argv) > 2 else 1200; os.makedirs(ziel, exist_ok=True)
    for name in sys.argv[3:] or BILDER:
        malen, p = BILDER[name]; b = np.clip(malen(Bild(breite), p), 0, 255)
        b = ton(b, *p['ton'])
        b += np.random.default_rng(1).normal(0, .8, b.shape)   # gegen Streifen im Himmel
        im = Image.fromarray(np.clip(b, 0, 255).astype('uint8')); out = min(breite, 804)
        im.filter(ImageFilter.GaussianBlur(.5*breite/1200)).resize((out, out), Image.LANCZOS).save(f'{ziel}/{name}.jpg', quality=86)

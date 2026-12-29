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

def bergsee(s, p):
    see = 640; img = himmel(s, p, s.verlauf(p['himmel']))
    for i, k in enumerate([(480, 250, 250, 411, .66, .8), (530, 230, 300, 431, .16, .7), (572, 190, 260, 462, .90), (618, 130, 210, 493, .02)]): img = kette(s, p, img, i, 4, *k[:5], see, *k[5:])
    return wasser(s, p, ufer(s, p, bank(s, p, img, see-36, 36, .8), see), see)
def meer(s, p):
    see = 520; img = himmel(s, p, s.verlauf(p['himmel']))
    for i, k in enumerate([(516, 90, 300, 811, .86), (522, 120, 260, 842, .04)]): img = kette(s, p, img, i, 2, *k[:5], see, *k[5:])
    return wasser(s, p, bank(s, p, img, see-14, 24, .8), see, 1.5)
def fels(s, p):
    img = himmel(s, p, s.verlauf(p['himmel']))
    for i, k in enumerate([(480, 170, 300, 611, .70), (560, 200, 280, 642, .16), (660, 200, 330, 677, .88), (770, 190, 300, 702, .10), (900, 200, 340, 733, .60)]):
        img = kette(s, p, img, i, 5, *k[:5], 560+i*95, *k[5:]); img = bank(s, p, img, 520+i*85, 34, .55*(1-i/6))
    return img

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

TAG = dict(ton=(1.3, .56, .80, 1.2), sonne=(700, 395), himmel=[(0, '2f6196'), (.18, '5f94bd'), (.33, 'b9ced3'), (.43, 'f7d6aa'), (.55, 'f3b98a'), (1, 'f3b98a')], schein='ffe9bd', scheink=.85, wolkel='fff0dc', wolked='8fa6bd', wolkek=.75,
    felsd=['7f97b2', '476b86', '2a5660', '173f38'], felsl=['dccfc4', 'bfba9a', '8caa70', '5f8f4a'], schnee=[.9, .9, .2, 0], schneel='fff3e2', schneed='94aeca', dunst=.46, nebel='f0d9c0', wald='12332c', wasser='2a676d', glanz=.8)
# Zurück, Titel, Knöpfe rechts und Datum auf 375 bis 440 Punkt Breite, das Datum auch in großer Schrift (auf dem SE liegt es höher und teils daneben). Daneben werden die Sterne allmählich heller.
RUHIG = [(45, 235, 125, 240), (320, 650, 125, 260), (670, 955, 125, 240), (225, 750, 240, 425)]
STERNE = dict(ton=(1.04, 1.0, .92, 1.05), rau=.36, rinne=170, mond=(830, 352, 23), sterne=5200, ruhig=RUHIG,
    himmel=[(0, '070a20'), (.16, '101840'), (.32, '222f6a'), (.43, '465296'), (.51, '8580c2'), (1, '8580c2')], schein='d2d0ff', band=(250, 190), bandbreite=95, bandd='454590', bandl='bdb6f2', bandk=.36, wolkel='8f9dd4', schleier=.35,
    ketten=[(470, 175, 210, 411, .30, .62), (492, 150, 250, 431, .06, .55), (500, 105, 230, 462, .98, .3), (508, 62, 190, 493, .34)],
    felsd=['3a427f', '262f66', '141d42', '080d22'], felsl=['5d61a6', '474c8e', '222d59', '101736'], schnee=[.45, .35, 0, 0], schneel='98a6dc', schneed='4a5897', dunst=.62, nebel='6c6cb2', wald='060a1a', wasser='0f1738', glanz=.95)
ZELT = dict(STERNE, sterne=8200, bandk=.30, ruhig=[*RUHIG[:3], (60, 940, 240, 700)], himmel=[(0, '070a20'), (.2, '101840'), (.5, '222a62'), (1, '34397c')], band=(560, 330), bandbreite=130)
SEE = dict(ton=(1.2, .70, .78, 1.15), sonne=(330, 455), himmel=[(0, '1d3a63'), (.2, '2f6288'), (.36, '6fa7b4'), (.46, 'cfd6c8'), (.53, 'f1d2b0'), (1, 'f1d2b0')], schein='ffe6c4', scheink=.75, weite=300, wolkel='e9e6e0', wolked='53789a', wolkek=.7,
    felsd=['4f7c92', '244f66'], felsl=['b3c3c0', '6d9a9c'], dunst=.45, nebel='d3dcd6', wasser='1f5670', glanz=.85)
FELS = dict(ton=(1.35, .72, .66, 1.05), sonne=(360, 400), rau=.44, rinne=70, talk=.8, himmel=[(0, '3b3f6b'), (.18, '87607f'), (.33, 'd98e72'), (.45, 'f8c58a'), (1, 'f8c58a')], schein='ffe2a4', scheink=.9, wolkel='ffd2a6', wolked='7d567b', wolkek=.75,
    felsd=['b57a78', '9a5552', '7a3a38', '552628', '35191f'], felsl=['f6c59b', 'ef9f68', 'd97a48', 'b45a38', '7f3d2e'], dunst=.52, nebel='f6b88a')
BILDER = dict(Landschaft=(bergsee, TAG), LandschaftNacht=(sternensee, STERNE), Sternenzelt=(sternenzelt, ZELT), LandschaftWasser=(meer, SEE), LandschaftFels=(fels, FELS))
if __name__ == '__main__':
    ziel = sys.argv[1]; breite = int(sys.argv[2]) if len(sys.argv) > 2 else 1200; os.makedirs(ziel, exist_ok=True)
    for name in sys.argv[3:] or BILDER:
        malen, p = BILDER[name]; b = np.clip(malen(Bild(breite), p), 0, 255)
        b = ton(b, *p['ton'])
        b += np.random.default_rng(1).normal(0, .8, b.shape)   # gegen Streifen im Himmel
        im = Image.fromarray(np.clip(b, 0, 255).astype('uint8')); out = min(breite, 804)
        im.filter(ImageFilter.GaussianBlur(.5*breite/1200)).resize((out, out), Image.LANCZOS).save(f'{ziel}/{name}.jpg', quality=86)

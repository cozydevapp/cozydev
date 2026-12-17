import numpy as np, sys
from PIL import Image, ImageOps
# The system's shadow solved into two layers: the rim over the panel and the shadow under it. Where the panel's
# rounded corner is partly see-through (mask m between 0 and 1) the shadow shows through it from below, so there
# out = rim + (1 - rim_a) * (m * form + (1 - m) * (1 - shadow_a) * back), the shadow being black.
# Run from the folder holding the captures dark2, light and maskR; writes the pictures into the folder given.
out = sys.argv[1]
def grey(d, n): return np.asarray(Image.open(f'{d}/{n}.png').convert('RGB')).astype(float)[..., 0]
# The corner mask: what of a white panel without a shadow comes through over black.
m = (grey('maskR', 'bk_fw') - grey('maskR', 'bk_fk')) / 255
for d, name in [('dark2', 'dark'), ('light', 'light')]:
    L = lambda n: grey(d, n)
    kk, wk, kw = L('bk_fk'), L('bw_fk'), L('bk_fw')
    kb = (wk - kk) / 255; kf = (kw - kk) / 255
    H, W = kk.shape; p = 120
    inside = np.zeros((H, W), bool); inside[p:H-p, p:W-p] = True
    rim_a = np.zeros((H, W)); sh_a = np.zeros((H, W))
    full = inside & (m >= 1); part = inside & (m > 0) & (m < 1); bare = inside & (m <= 0)
    rim_a[full] = 1 - kf[full]
    T = np.where(part, kf / np.where(m > 0, m, 1), 1)
    rim_a[part] = 1 - T[part]
    sh_a[part] = 1 - kb[part] / np.maximum(T[part] * (1 - m[part]), 1e-9)
    rim_a[bare] = 1 - kb[bare]
    sh_a[~inside] = 1 - kb[~inside]
    rim_a = np.clip(rim_a, 0, 1); sh_a = np.clip(sh_a, 0, 1)
    assert kk[~inside].max() == 0
    rim_c = np.where(rim_a > 0, kk / np.maximum(rim_a, 1e-9), 0)
    # check: rebuild the four captures from the two layers
    def build(B, F):
        under = (1 - m) * (1 - sh_a) * B + m * F
        under = np.where(inside, under, (1 - sh_a) * B)
        return rim_a * rim_c + (1 - rim_a) * under
    for B, F, got in [(0, 0, kk), (255, 0, wk), (0, 255, kw)]:
        print(name, 'rebuild', B, F, 'max err', np.abs(build(B, F) - got).max().round(3))
    print(name, 'partial shadow alpha range', sh_a[part].min().round(3), sh_a[part].max().round(3))
    m_ = 48
    rows = list(range(p-m_, 178)) + [178, 179] + list(range(862, H-p+m_))
    cols = list(range(p-m_, 182)) + [182, 183] + list(range(538, W-p+m_))
    ix = np.ix_(rows, cols)
    for part_name, A, C in [('shadow', sh_a, np.zeros_like(kk)), ('rim', rim_a, rim_c)]:
        rgba = np.zeros(A[ix].shape + (4,), np.uint8)
        rgba[..., :3] = np.clip(np.round(C[ix]), 0, 255).astype(np.uint8)[..., None]
        rgba[..., 3] = np.round(A[ix] * 255).astype(np.uint8)
        img = Image.fromarray(rgba, 'RGBA')
        img.save(f'{out}/panel-{part_name}-{name}@2x.png')
        ImageOps.mirror(img).save(f'{out}/panel-{part_name}-{name}-left@2x.png')

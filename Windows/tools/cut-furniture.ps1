# Builds the detailed furniture from the generated 3x3 sheet (flat magenta background).
# One pixel of the original art becomes 4x4 pixels. Every file has the original's width, stands on the
# original's bottom edge, and has 24 original pixels of room above it.
param([Parameter(Mandatory)][string]$Sheet, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Imaging; using System.IO; using System.Runtime.InteropServices;
public class Furniture {
  const int K = 4, Room = 24, Clear = unchecked((int)0xFFFF00FF);
  int W, H; int[] p; double s; string dir;
  public Furniture(string sheet, string dir) {
    this.dir = dir;
    using (var file = new Bitmap(sheet)) using (var bmp = new Bitmap(file.Width, file.Height, PixelFormat.Format32bppArgb)) {
      W = file.Width; H = file.Height; p = new int[W * H]; s = W / 1932.0;
      using (var g = Graphics.FromImage(bmp)) g.DrawImage(file, 0, 0, W, H);
      var d = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
      Marshal.Copy(d.Scan0, p, 0, p.Length); bmp.UnlockBits(d);
    }
  }
  bool Solid(int x, int y) { int c = p[y * W + x]; return Math.Min((c >> 16) & 255, c & 255) - ((c >> 8) & 255) < 45; }
  // Source coordinates are those of a 1932 pixel wide sheet.
  Rectangle Box(int cell) {
    int x0 = cell % 3 * W / 3, y0 = cell / 3 * H / 3, l = W, r = 0, t = H, b = 0;
    for (int y = y0; y < y0 + H / 3; y++) { int n = 0; for (int x = x0; x < x0 + W / 3; x++) if (Solid(x, y)) n++;
      if (n > 3) { t = Math.Min(t, y); b = Math.Max(b, y + 1); } }
    for (int x = x0; x < x0 + W / 3; x++) { int n = 0; for (int y = y0; y < y0 + H / 3; y++) if (Solid(x, y)) n++;
      if (n > 3) { l = Math.Min(l, x); r = Math.Max(r, x + 1); } }
    return Rectangle.FromLTRB(l, t, r, b);
  }
  // Draws a source box so that its bottom left corner is at (x, bottom) and it is `width` wide, in original pixels.
  void Place(int[] art, int aw, int ah, Rectangle box, double x, double bottom, double width, bool mirror, Func<double, double, bool> keep) {
    double k = box.Width / (width * K), left = x * K, top = (bottom + Room) * K - box.Height / k;
    for (int py = Math.Max(0, (int)top); py < ah; py++) for (int px = Math.Max(0, (int)left); px < aw; px++) {
      double u = (px - left) * k, v = (py - top) * k; if (u + k <= 0 || u >= box.Width || v + k <= 0 || v >= box.Height) continue;
      int all = 0, on = 0, R = 0, G = 0, B = 0;
      for (int y = (int)Math.Floor(v); y < Math.Max(Math.Floor(v) + 1, Math.Floor(v + k)); y++)
        for (int i = (int)Math.Floor(u); i < Math.Max(Math.Floor(u) + 1, Math.Floor(u + k)); i++) {
          all++; if (i < 0 || y < 0 || i >= box.Width || y >= box.Height) continue;
          int sx = mirror ? box.Right - 1 - i : box.Left + i, sy = box.Top + y;
          if (!Solid(sx, sy) || (keep != null && !keep(sx / s, sy / s))) continue;
          int c = p[sy * W + sx]; on++; R += (c >> 16) & 255; G += (c >> 8) & 255; B += c & 255;
        }
      if (on * 5 < all) continue;
      double a = (double)on / all; int o = art[py * aw + px], oa = (o >> 24) & 255; if (oa == 0) { art[py * aw + px] = Color.FromArgb((int)(255 * a), R / on, G / on, B / on).ToArgb(); continue; }
      art[py * aw + px] = Color.FromArgb(Math.Max(oa, (int)(255 * a)), (int)(R / on * a + ((o >> 16) & 255) * (1 - a)), (int)(G / on * a + ((o >> 8) & 255) * (1 - a)), (int)(B / on * a + (o & 255) * (1 - a))).ToArgb();
    }
  }
  void Save(string name, int w, int h, Action<int[], int, int> draw) {
    int aw = w * K, ah = (h + Room) * K; var art = new int[aw * ah]; draw(art, aw, ah);
    using (var o = new Bitmap(aw, ah, PixelFormat.Format32bppArgb)) {
      var d = o.LockBits(new Rectangle(0, 0, aw, ah), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
      Marshal.Copy(art, 0, d.Scan0, art.Length); o.UnlockBits(d); o.Save(Path.Combine(dir, name + ".png"), ImageFormat.Png);
    }
  }
  void Fit(string name, int cell, int w, int h, double x, double width) {
    var box = Box(cell); Save(name, w, h, (a, aw, ah) => Place(a, aw, ah, box, x, h, width, false, null));
  }
  void MoveDown(int x0, int x1, int y0, int y1, int by, bool cover) {
    int d = (int)(by * s);
    for (int y = (int)(y1 * s); y >= (int)(y0 * s); y--) for (int x = (int)(x0 * s); x < x1 * s; x++) {
      if (cover || Solid(x, y)) p[(y + d) * W + x] = p[y * W + x];
      p[y * W + x] = Clear;
    }
  }
  public void Run() {
    Fit("desk-lamp", 0, 111, 93, 0, 111); Fit("desk-double", 1, 111, 97, 0, 111); Fit("desk-single", 2, 111, 93, 0, 111);
    Fit("rack", 5, 77, 77, 0, 77); Fit("sofa", 7, 89, 71, 0, 89); Fit("plant", 8, 43, 53, 4.5, 36);
    // The shelves are drawn facing the other way, and two of them fill the place of one low original.
    var plain = Box(3); var plant = Box(4); double wide = 48.5, next = 35.5;
    foreach (var first in new[] { plain, plant })
      Save(first == plain ? "shelves" : "shelves-plant", 89, 87, (a, aw, ah) => {
        Place(a, aw, ah, plain, 3 + next, 83 - next / 2, wide, true, null);
        Place(a, aw, ah, first, 3, 83, wide * first.Width / plain.Width, true, null);
      });
    // A lower back and a lower seat, so that whoever sits there stays visible.
    MoveDown(180, 345, 1405, 1500, 90, true); MoveDown(180, 475, 1405, 1690, 55, false);
    var chair = Box(6);
    Save("chair", 38, 27, (a, aw, ah) => Place(a, aw, ah, chair, 1, 27, 35, false, null));
    Save("chair-back", 38, 27, (a, aw, ah) => Place(a, aw, ah, chair, 1, 27, 35, false, (x, y) => y < 1735 && x < 338 + (y - 1600) * 0.1));
  }
}
'@
[Furniture]::new((Resolve-Path -LiteralPath $Sheet).ProviderPath, (Resolve-Path -LiteralPath $Out).ProviderPath).Run()

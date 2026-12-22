# Builds bubbles.png from the generated 3x3 bubble sheet (flat magenta background).
# The output holds nine 168x160 frames in reading order.
param([Parameter(Mandatory)][string]$Sheet, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Bubbles {
  const int FW = 168, FH = 160;
  public static string Run(string sheet, string path) {
    int W, H; int[] p;
    using (var file = new Bitmap(sheet)) using (var bmp = new Bitmap(file.Width, file.Height, PixelFormat.Format32bppArgb)) {
      W = file.Width; H = file.Height; p = new int[W * H];
      using (var g = Graphics.FromImage(bmp)) g.DrawImage(file, 0, 0, W, H);
      var d = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
      Marshal.Copy(d.Scan0, p, 0, p.Length); bmp.UnlockBits(d);
    }
    // Only magenta connected to the border is background, so pink and purple inside the icons stay.
    var back = new bool[W * H]; var todo = new Stack<int>(); todo.Push(0); back[0] = true;
    while (todo.Count > 0) {
      int n = todo.Pop(), x = n % W, y = n / W;
      foreach (int m in new[] { x > 0 ? n - 1 : -1, x < W - 1 ? n + 1 : -1, y > 0 ? n - W : -1, y < H - 1 ? n + W : -1 }) {
        if (m < 0 || back[m]) continue;
        int c = p[m]; if (Math.Min((c >> 16) & 255, c & 255) - ((c >> 8) & 255) < 45) continue;
        back[m] = true; todo.Push(m);
      }
    }
    var log = "";
    using (var o = new Bitmap(FW * 9, FH, PixelFormat.Format32bppArgb)) {
      for (int i = 0; i < 9; i++) {
        int x0 = i % 3 * W / 3, y0 = i / 3 * H / 3, l = W, r = 0, t = H, b = 0;
        for (int y = y0; y < y0 + H / 3; y++) for (int x = x0; x < x0 + W / 3; x++) if (!back[y * W + x]) {
          l = Math.Min(l, x); r = Math.Max(r, x + 1); t = Math.Min(t, y); b = Math.Max(b, y + 1);
        }
        log += (r - l) + "x" + (b - t) + " ";
        for (int py = 0; py < FH; py++) for (int px = 0; px < FW; px++) {
          int all = 0, on = 0, R = 0, G = 0, B = 0;
          for (int y = t + py * (b - t) / FH; y < t + (py + 1) * (b - t) / FH; y++)
            for (int x = l + px * (r - l) / FW; x < l + (px + 1) * (r - l) / FW; x++) {
              all++; if (back[y * W + x]) continue;
              int c = p[y * W + x]; on++; R += (c >> 16) & 255; G += (c >> 8) & 255; B += c & 255;
            }
          if (on * 5 >= all) o.SetPixel(i * FW + px, py, Color.FromArgb(255 * on / all, R / on, G / on, B / on));
        }
      }
      o.Save(path, ImageFormat.Png);
    }
    return log;
  }
}
'@
[Bubbles]::Run((Resolve-Path -LiteralPath $Sheet).ProviderPath, (Join-Path (Resolve-Path -LiteralPath $Out).ProviderPath 'bubbles.png'))

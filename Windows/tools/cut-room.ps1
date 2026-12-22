# Cuts the empty room out of its flat magenta background and lays it exactly over the original floor.png.
# One pixel of the original becomes 3x3 pixels. Day and night go through the same steps.
param([Parameter(Mandatory)][string]$Day, [Parameter(Mandatory)][string]$Night, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Room {
  const int K = 3;
  static int[] Read(Bitmap b) {
    var p = new int[b.Width * b.Height];
    var d = b.LockBits(new Rectangle(0, 0, b.Width, b.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
    Marshal.Copy(d.Scan0, p, 0, p.Length); b.UnlockBits(d); return p;
  }
  static Rectangle Bounds(int[] p, int w, int h) {
    int l = w, r = 0, t = h, b = 0;
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) if (((p[y * w + x] >> 24) & 255) > 128) {
      l = Math.Min(l, x); r = Math.Max(r, x + 1); t = Math.Min(t, y); b = Math.Max(b, y + 1); }
    return Rectangle.FromLTRB(l, t, r, b);
  }
  static bool Magenta(int c, int limit) { return Math.Min((c >> 16) & 255, c & 255) - ((c >> 8) & 255) >= limit; }
  public static string Cut(string file, string original, string output) {
    using (var source = new Bitmap(file)) using (var old = new Bitmap(original)) {
      int w = source.Width, h = source.Height; var p = Read(source);
      // The background is filled from the border, so that purple light inside the room stays.
      var queue = new Queue<int>(); var gone = new bool[w * h];
      Action<int> visit = i => { if (!gone[i] && Magenta(p[i], 90)) { gone[i] = true; queue.Enqueue(i); } };
      for (int x = 0; x < w; x++) { visit(x); visit((h - 1) * w + x); }
      for (int y = 0; y < h; y++) { visit(y * w); visit(y * w + w - 1); }
      while (queue.Count > 0) { int i = queue.Dequeue(), x = i % w;
        if (x > 0) visit(i - 1); if (x < w - 1) visit(i + 1); if (i >= w) visit(i - w); if (i < w * (h - 1)) visit(i + w); }
      // The blended edge goes too.
      for (int round = 0; round < 3; round++) { var edge = new List<int>();
        for (int y = 1; y < h - 1; y++) for (int x = 1; x < w - 1; x++) { int i = y * w + x;
          if (!gone[i] && (gone[i - 1] || gone[i + 1] || gone[i - w] || gone[i + w]) && (round == 0 || Magenta(p[i], 25))) edge.Add(i); }
        foreach (int i in edge) gone[i] = true; }
      for (int i = 0; i < p.Length; i++) if (gone[i]) p[i] = 0;
      Rectangle from = Bounds(p, w, h), to = Bounds(Read(old), old.Width, old.Height);
      using (var cut = new Bitmap(w, h, PixelFormat.Format32bppArgb)) using (var o = new Bitmap(old.Width * K, old.Height * K, PixelFormat.Format32bppArgb)) {
        var d = cut.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        Marshal.Copy(p, 0, d.Scan0, p.Length); cut.UnlockBits(d);
        using (var g = Graphics.FromImage(o)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
          g.DrawImage(cut, new Rectangle(to.X * K, to.Y * K, to.Width * K, to.Height * K), from, GraphicsUnit.Pixel); }
        o.Save(output, ImageFormat.Png);
      }
      return output + "  room " + from + "  original " + to + "  scale " + (double)from.Width / to.Width + " x " + (double)from.Height / to.Height;
    }
  }
}
'@
$original = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\assets\floor.png')).ProviderPath
$folder = (Resolve-Path -LiteralPath $Out).ProviderPath
[Room]::Cut((Resolve-Path -LiteralPath $Day).ProviderPath, $original, (Join-Path $folder 'room.png'))
[Room]::Cut((Resolve-Path -LiteralPath $Night).ProviderPath, $original, (Join-Path $folder 'room-night.png'))

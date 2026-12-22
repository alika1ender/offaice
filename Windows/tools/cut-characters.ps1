# Builds agent0..11.png from the generated character sheets (flat magenta background).
# Each output holds twelve 320x320 frames.
#   Facing us: rest, walk, walk (other leg), hand raised, typing (from behind), sofa
#   From behind: rest, walk, walk (other leg), reaching; then seated with a hand raised, and asleep on the sofa
#   Standing, Walking : 4x3 sheets, one character per cell
#   PosesA, PosesB    : 6x6 sheets, one character per row, one frame per column
#   BacksA, BacksB    : the same layout for the second six frames
param(
  [Parameter(Mandatory)][string]$Standing, [Parameter(Mandatory)][string]$Walking,
  [Parameter(Mandatory)][string]$PosesA, [Parameter(Mandatory)][string]$PosesB,
  [Parameter(Mandatory)][string]$BacksA, [Parameter(Mandatory)][string]$BacksB,
  [Parameter(Mandatory)][string]$Out
)
$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Imaging; using System.IO; using System.Runtime.InteropServices;
class Sheet {
  public int W, H; public int[] P;
  public Sheet(string path) {
    using (var file = new Bitmap(path)) using (var bmp = new Bitmap(file.Width, file.Height, PixelFormat.Format32bppArgb)) {
      W = file.Width; H = file.Height; P = new int[W * H];
      using (var g = Graphics.FromImage(bmp)) g.DrawImage(file, 0, 0, W, H);
      var d = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
      Marshal.Copy(d.Scan0, P, 0, P.Length); bmp.UnlockBits(d);
    }
  }
  // Magenta, and the tint JPEG leaves around outlines, has red and blue well above green.
  public bool Solid(int x, int y) {
    int c = P[y * W + x]; return Math.Min((c >> 16) & 255, c & 255) - ((c >> 8) & 255) < 45;
  }
  public Rectangle Box(int col, int row, int cols, int rows) {
    int x0 = col * W / cols, x1 = (col + 1) * W / cols, y0 = row * H / rows, y1 = (row + 1) * H / rows;
    int l = x1, r = x0, t = y1, b = y0; var column = new int[W];
    for (int y = y0; y < y1; y++) {
      int n = 0; for (int x = x0; x < x1; x++) if (Solid(x, y)) { n++; column[x]++; }
      if (n > 3) { t = Math.Min(t, y); b = y; }
    }
    for (int x = x0; x < x1; x++) if (column[x] > 3) { l = Math.Min(l, x); r = x; }
    return Rectangle.FromLTRB(l, t, r + 1, b + 1);
  }
  // Covers a rectangle given in the coordinates of a 2000 pixel wide sheet.
  public void Paint(double x0, double y0, double x1, double y1, Color c) {
    double s = W / 2000.0;
    for (int y = (int)(y0 * s); y < y1 * s; y++) for (int x = (int)(x0 * s); x < x1 * s; x++) P[y * W + x] = c.ToArgb();
  }
  // Horizontal centre of the solid pixels in the lowest `part` of the box.
  public double Centre(Rectangle box, double part) {
    long sum = 0, n = 0;
    for (int y = (int)(box.Bottom - box.Height * part); y < box.Bottom; y++)
      for (int x = box.Left; x < box.Right; x++) if (Solid(x, y)) { sum += x; n++; }
    return (double)sum / n;
  }
}
public static class Cutter {
  const int F = 320, Tallest = 300;
  static int[] Sample(Sheet s, Rectangle box, double left, double top, double k) {
    var art = new int[F * F];
    for (int py = 0; py < F; py++) for (int px = 0; px < F; px++) {
      // Average the character's own pixels; how much of the block they cover becomes the alpha.
      int all = 0, on = 0, R = 0, G = 0, B = 0;
      int x0 = (int)Math.Floor(left + px * k), x1 = Math.Max(x0 + 1, (int)Math.Floor(left + (px + 1) * k));
      int y0 = (int)Math.Floor(top + py * k), y1 = Math.Max(y0 + 1, (int)Math.Floor(top + (py + 1) * k));
      for (int y = y0; y < y1; y++) for (int x = x0; x < x1; x++) {
        all++; if (!box.Contains(x, y) || !s.Solid(x, y)) continue;
        int c = s.P[y * s.W + x]; on++; R += (c >> 16) & 255; G += (c >> 8) & 255; B += c & 255;
      }
      if (on * 5 >= all) art[py * F + px] = Color.FromArgb(255 * on / all, R / on, G / on, B / on).ToArgb();
    }
    return art;
  }
  static int Difference(int a, int b) {
    bool x = ((a >> 24) & 255) > 127, y = ((b >> 24) & 255) > 127;
    if (!x && !y) return 0; if (x != y) return 120;
    int d = Math.Abs(((a >> 16) & 255) - ((b >> 16) & 255)) + Math.Abs(((a >> 8) & 255) - ((b >> 8) & 255)) + Math.Abs((a & 255) - (b & 255));
    return Math.Min(d, 120);
  }
  // The shift that puts the head and shoulders of `art` on those of `rest`.
  static Point Align(int[] rest, int[] art) {
    long best = long.MaxValue; var at = Point.Empty;
    for (int dy = -20; dy <= 20; dy++) for (int dx = -60; dx <= 60; dx++) {
      long cost = 0;
      for (int y = 24; y < 166; y += 4) for (int x = 64; x < F - 64; x += 4)
        cost += Difference(rest[y * F + x], art[(y + dy) * F + x + dx]);
      if (cost < best) { best = cost; at = new Point(dx, dy); }
    }
    at.Y = Math.Max(0, at.Y); // Moving a pose down would cut off its feet.
    return at;
  }
  public static string Run(string standing, string walking, string a, string b, string backA, string backB, string dir) {
    Sheet stand = new Sheet(standing), walk = new Sheet(walking); var poses = new[] { new Sheet(a), new Sheet(b) }; var backs = new[] { new Sheet(backA), new Sheet(backB) };
    // Anubis sleeps with his eyes open on the sheet; only the lower lids stay.
    var fur = Color.FromArgb(45, 46, 60);
    backs[0].Paint(1797.6, 1452, 1826, 1462.8, fur); backs[0].Paint(1849.6, 1451.6, 1858.4, 1461.8, fur);
    if (stand.W != walk.W || stand.H != walk.H) throw new Exception("Standing and walking sheets differ in size");
    // The ninja's plain headband exists only on the walking sheet, drawn in the same place.
    for (int y = 0; y < stand.H / 6; y++) Array.Copy(walk.P, y * walk.W, stand.P, y * stand.W, stand.W / 4);
    // These rest poses come from the pose sheets, so that a staff or scythe does not appear on stopping.
    var fromPoses = new[] { 1, 2, 8, 9 };
    var boxes = new Rectangle[12]; int max = 0; var log = "";
    for (int i = 0; i < 12; i++) { boxes[i] = stand.Box(i % 4, i / 4, 4, 3); max = Math.Max(max, boxes[i].Height); }
    double k0 = (double)max / Tallest;
    for (int i = 0; i < 12; i++) {
      var s = poses[i / 6]; int row = i % 6; var frames = new int[12][];
      double k = s.Box(1, row, 6, 6).Height / (boxes[i].Height / k0);
      log += "agent" + i + " scale " + k.ToString("0.00") + " shifts";
      for (int f = 0; f < 6; f++) {
        if (f == 0 && Array.IndexOf(fromPoses, i) < 0) {
          frames[0] = Sample(stand, boxes[i], stand.Centre(boxes[i], 0.1) - F / 2 * k0, boxes[i].Bottom - F * k0, k0);
          continue;
        }
        var box = s.Box(f, row, 6, 6);
        double left = s.Centre(box, f == 0 ? 0.1 : 1) - F / 2 * k, top = box.Bottom - F * k;
        frames[f] = Sample(s, box, left, top, k);
        if (f > 0 && f < 4) {
          var d = Align(frames[0], frames[f]); log += " " + d.X + "," + d.Y;
          frames[f] = Sample(s, box, left + d.X * k, top + d.Y * k, k);
        }
      }
      var t = backs[i / 6]; double body = s.Box(1, row, 6, 6).Height / k, kb = t.Box(1, row, 6, 6).Height / body;
      for (int f = 0; f < 6; f++) {
        // The viking's long fur is missing while he walks, so he also stands in his first step.
        var box = t.Box(i == 5 && f == 0 ? 1 : f, row, 6, 6);
        double left = t.Centre(box, f == 0 ? 0.1 : 1) - F / 2 * kb, top = box.Bottom - F * kb;
        var art = Sample(t, box, left, top, kb);
        if (f > 0) {
          var d = Align(f < 4 ? frames[6] : frames[f], art); log += " " + d.X + "," + d.Y;
          art = Sample(t, box, left + d.X * kb, top + d.Y * kb, kb);
        }
        frames[6 + f] = art;
      }
      using (var o = new Bitmap(F * 12, F, PixelFormat.Format32bppArgb)) {
        for (int f = 0; f < 12; f++) {
          bool clipped = false;
          for (int y = 0; y < F; y++) for (int x = 0; x < F; x++) {
            int c = frames[f][y * F + x]; if (c == 0) continue;
            clipped |= x == 0 || x == F - 1 || y == 0; o.SetPixel(f * F + x, y, Color.FromArgb(c));
          }
          if (clipped) log += " CLIPPED:" + f;
        }
        o.Save(Path.Combine(dir, "agent" + i + ".png"), ImageFormat.Png);
      }
      log += "\n";
    }
    return log;
  }
}
'@
$paths = $Standing, $Walking, $PosesA, $PosesB, $BacksA, $BacksB, $Out | ForEach-Object { (Resolve-Path -LiteralPath $_).ProviderPath }
[Cutter]::Run($paths[0], $paths[1], $paths[2], $paths[3], $paths[4], $paths[5], $paths[6])

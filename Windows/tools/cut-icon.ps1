# Builds the app icon: the drawing from the generated picture, enlarged on a flat plum rounded square.
param([Parameter(Mandatory)][string]$Picture, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Imaging;
public static class Icon {
  const int Side = 512; static readonly Color Plum = Color.FromArgb(0x33, 0x25, 0x3E);
  static bool Drawn(Color c) { return Math.Abs(c.R - Plum.R) + Math.Abs(c.G - Plum.G) + Math.Abs(c.B - Plum.B) > 34; }
  public static void Make(string file, string output) {
    using (var b = new Bitmap(file)) using (var o = new Bitmap(Side, Side, PixelFormat.Format32bppArgb)) {
      // Everything that is not plum in the middle 60% belongs to the drawing.
      int l = b.Width, r = 0, t = b.Height, d = 0;
      for (int y = b.Height / 5; y < b.Height * 4 / 5; y++) for (int x = b.Width / 5; x < b.Width * 4 / 5; x++) if (Drawn(b.GetPixel(x, y))) {
        l = Math.Min(l, x); r = Math.Max(r, x + 1); t = Math.Min(t, y); d = Math.Max(d, y + 1); }
      using (var cut = b.Clone(Rectangle.FromLTRB(l, t, r, d), PixelFormat.Format32bppArgb)) using (var g = Graphics.FromImage(o)) using (var shape = new GraphicsPath()) {
        for (int y = 0; y < cut.Height; y++) for (int x = 0; x < cut.Width; x++) if (!Drawn(cut.GetPixel(x, y))) cut.SetPixel(x, y, Plum);
        g.SmoothingMode = SmoothingMode.AntiAlias; g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        int c = 230, e = Side - c; shape.AddArc(0, 0, c, c, 180, 90); shape.AddArc(e, 0, c, c, 270, 90); shape.AddArc(e, e, c, c, 0, 90); shape.AddArc(0, e, c, c, 90, 90); shape.CloseFigure();
        using (var fill = new SolidBrush(Plum)) g.FillPath(fill, shape);
        double k = Side * 0.8 / Math.Max(cut.Width, cut.Height); int w = (int)(cut.Width * k), h = (int)(cut.Height * k);
        g.DrawImage(cut, new Rectangle((Side - w) / 2, (Side - h) / 2, w, h));
      }
      o.Save(output, ImageFormat.Png);
    }
  }
}
'@
[Icon]::Make((Resolve-Path -LiteralPath $Picture).ProviderPath, (Join-Path (Resolve-Path -LiteralPath $Out).ProviderPath 'logo.png'))

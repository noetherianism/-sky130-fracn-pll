import os
import klayout.lay as lay

gds_path = os.path.abspath("layout/pll_fracn/pll_fracn_top.gds")
lyp_path = "/home/raihan/.ciel/sky130A/libs.tech/klayout/tech/sky130A.lyp"
out_png = os.path.abspath("docs/fracn/03_pll_fracn_top_layout.png")

os.makedirs(os.path.dirname(out_png), exist_ok=True)

lv = lay.LayoutView()
lv.load_layout(gds_path, True)
if os.path.exists(lyp_path):
    lv.load_layer_props(lyp_path)
lv.max_hier()
lv.zoom_fit()
lv.set_config("background-color", "#0b0e14")
lv.set_config("grid-visible", "false")
lv.save_image(out_png, 2200, 2000)
print(f"Saved KLayout render to {out_png}")

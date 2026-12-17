import os
import klayout.lay as lay
import klayout.db as db

gds_path = os.path.abspath("layout/pll_fracn/pll_fracn_top.gds")
lyp_path = "/home/raihan/.ciel/sky130A/libs.tech/klayout/tech/sky130A.lyp"
out_full = os.path.abspath("paper_elsevier/figures/fig2_full_hq.png")
out_zoom = os.path.abspath("paper_elsevier/figures/fig2_zoom_hq.png")

lv = lay.LayoutView()
lv.load_layout(gds_path, True)
if os.path.exists(lyp_path):
    lv.load_layer_props(lyp_path)
lv.max_hier()
lv.set_config("background-color", "#0b0e14")
lv.set_config("grid-visible", "false")

# Full Rev-4 chip box: [-10, 736] (746 um) x [-10, 776] (786 um) -> ratio 746/786
lv.zoom_box(db.DBox(-10.0, -10.0, 736.0, 776.0))
lv.save_image(out_full, 2984, 3144)

# Zoom on analog cp_dem_array + lpf_gear_3rd: [16, 406] (390 um) x [6, 162] (156 um) -> ratio 2.5:1
lv.zoom_box(db.DBox(16.0, 6.0, 406.0, 162.0))
lv.save_image(out_zoom, 3250, 1300)
print(f"Saved {out_full} and {out_zoom}")

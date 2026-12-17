#!/usr/bin/env python3
"""Generate PVT corner sweep netlists for the 4-stage Differential Ring VCO."""

from __future__ import annotations

import os

CORNERS = [
    ("tt_27c", "tt", 27, 1.80, 2, True),
    ("ss_85c", "ss", 85, 1.62, 5, False),
    ("ff_m40c", "ff", -40, 1.98, 2, False),
]

TEMPLATE = """* PVT Sweep Testbench: {tag} (corner={corner}, T={temp}C, VDD={vdd}V)
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {corner}
.include "sim/vco/vco_diff4.spice"

.temp {temp}
.param vdd_val={vdd}
.param vctrl_val=0.9

Vdd   vdd   0 DC {{vdd_val}}
Vss   vss   0 DC 0
Vctrl vctrl 0 DC {{vctrl_val}}
Vcb0  cb0   0 DC {cb0}
Vcb1  cb1   0 DC {cb1}
Vcb2  cb2   0 DC {cb2}

Xdut vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f

.ic v(i_p)={ic_hi:.2f} v(i_n)={ic_lo:.2f} v(q_p)={ic_mid:.2f} v(q_n)={ic_mid:.2f}

.control
  set filetype=ascii
  set wr_singlescale
  shell mkdir -p sim/vco/results
  echo "vctrl,freq_mhz,pwr_mw,vsw_mv,vbp,vbn,iq_deg" > sim/vco/results/vco_sweep_{tag}.csv

  foreach vc 0.30 0.40 0.50 0.60 0.70 0.80 0.90 1.00 1.10 1.20 1.30 1.40 1.50
    alter Vctrl = $vc
    tran 25p 95n uic
    meas tran t1 when v(clk_out)={vmid:.3f} rise=1 td=35n
    meas tran t2 when v(clk_out)={vmid:.3f} rise=6 td=35n
    let fmhz = 5 / (t2 - t1) / 1e6
    meas tran idd avg i(Vdd) from=40n to=90n
    let pmw = -idd * {vdd} * 1e3
    meas tran ipmax max v(i_p) from=40n to=90n
    meas tran ipmin min v(i_p) from=40n to=90n
    let vsw = (ipmax - ipmin) * 1e3
    meas tran vbp_a avg v(xdut.vbp) from=40n to=90n
    meas tran vbn_a avg v(xdut.vbn) from=40n to=90n
    let vdi = v(i_p) - v(i_n)
    let vdq = v(q_p) - v(q_n)
    meas tran tiz when vdi=0 rise=2 td=40n
    meas tran tqz when vdq=0 rise=2 td=40n
    let per = (t2 - t1) / 5
    let iq = ((tqz - tiz) / per) * 360
    if iq < 0
      let iq = iq + 360
    end
    echo "$vc,$&fmhz,$&pmw,$&vsw,$&vbp_a,$&vbn_a,$&iq" >> sim/vco/results/vco_sweep_{tag}.csv
  end
{wave_dump}
  quit
.endc
.end
"""

WAVE_BLOCK = """
  * Export 10 ns steady-state waveform at Vctrl=0.90V for I/Q & clock inspection
  alter Vctrl = 0.90
  tran 10p 50n 40n uic
  wrdata sim/vco/results/vco_wave_tt.txt v(clk_out) v(i_p) v(i_n) v(q_p) v(q_n)
"""


def main() -> None:
    os.makedirs("sim/vco", exist_ok=True)
    for tag, corner, temp, vdd, cb, dump_wave in CORNERS:
        txt = TEMPLATE.format(
            tag=tag,
            corner=corner,
            temp=temp,
            vdd=vdd,
            cb0=vdd if (cb & 1) else 0,
            cb1=vdd if (cb & 2) else 0,
            cb2=vdd if (cb & 4) else 0,
            vmid=0.5 * vdd,
            ic_hi=0.95 * vdd,
            ic_lo=0.05 * vdd,
            ic_mid=0.50 * vdd,
            wave_dump=WAVE_BLOCK if dump_wave else "",
        )
        path = f"sim/vco/tb_vco_sweep_{tag}.spice"
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(txt)
        print(f"Wrote {path}")


if __name__ == "__main__":
    main()

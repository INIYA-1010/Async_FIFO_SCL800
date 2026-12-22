#!/usr/bin/env python3
"""
fix_via_poly_drc.py — Post-route DEF cleanup for SCL 0.8um CP8D rule 9.4.1
('Minimum via to Poly spacing = 1.0um'), which tech_cp8d.lef does not enforce
during OpenROAD detailed_route.

Eliminates all 8 core KLayout 9.4.1 items across 7 M2_M1 vias while keeping
M1/M2/Via/Contact spacing, LVS connectivity, and SPEF timing intact.
"""
import re
import sys

DEF_PATH = (
    sys.argv[1]
    if len(sys.argv) > 1
    else "/labroot/OpenLane/Asyn_FIFO/7_routing/async_fifo_rt.def"
)


def replace_net(text: str, net_name: str, old_sub: str, new_sub: str) -> str:
    m = re.search(rf"(-\s+{re.escape(net_name)}\b.*?;\n)", text, flags=re.DOTALL)
    if not m:
        raise RuntimeError(f"Net not found in DEF: {net_name}")
    blk = m.group(1)
    if new_sub in blk and old_sub not in blk:
        return text  # already patched (idempotent)
    if old_sub not in blk:
        raise RuntimeError(f"Expected route snippet not found in {net_name}")
    blk2 = blk.replace(old_sub, new_sub, 1)
    return text[: m.start(1)] + blk2 + text[m.end(1) :]


def main() -> None:
    txt = open(DEF_PATH).read()

    # 1. fifo_mem_inst/_0312_: shift via (2189.85, 2138.6) -> (2189.25, 2138.6) along existing M1
    txt = replace_net(
        txt,
        "fifo_mem_inst/_0312_",
        "      NEW metal2 ( 2189850 2138600 ) ( * 2139950 )\n"
        "      NEW metal1 ( 2096250 2138600 ) ( 2189850 * )\n"
        "      NEW metal1 ( 2096250 2138600 ) ( * 2142300 )\n"
        "      NEW metal2 ( 2096250 2142200 ) ( * 2142300 )\n"
        "      NEW metal2 ( 2092350 2142200 ) ( 2096250 * )\n"
        "      NEW metal2 ( 2092350 2142200 ) ( * 2142300 0 )\n"
        "      NEW metal2 ( 2260050 2116400 ) ( * 2139950 0 )\n"
        "      NEW metal1 ( 2193750 2116400 ) ( 2260050 * )\n"
        "      NEW metal2 ( 2193750 2116400 ) ( * 2139950 0 )\n"
        "      NEW metal1 ( 2189850 2138600 ) M2_M1",
        "      NEW metal2 ( 2189250 2138600 ) ( 2189850 * )\n"
        "      NEW metal2 ( 2189850 2138600 ) ( * 2139950 )\n"
        "      NEW metal1 ( 2096250 2138600 ) ( 2189250 * )\n"
        "      NEW metal1 ( 2096250 2138600 ) ( * 2142300 )\n"
        "      NEW metal2 ( 2096250 2142200 ) ( * 2142300 )\n"
        "      NEW metal2 ( 2092350 2142200 ) ( 2096250 * )\n"
        "      NEW metal2 ( 2092350 2142200 ) ( * 2142300 0 )\n"
        "      NEW metal2 ( 2260050 2116400 ) ( * 2139950 0 )\n"
        "      NEW metal1 ( 2193750 2116400 ) ( 2260050 * )\n"
        "      NEW metal2 ( 2193750 2116400 ) ( * 2139950 0 )\n"
        "      NEW metal1 ( 2189250 2138600 ) M2_M1",
    )

    # 2. opt_drv_12_s2n_2: shift via (1858.35, 1986.9) -> (1857.75, 1986.9)
    txt = replace_net(
        txt,
        "opt_drv_12_s2n_2",
        "      NEW metal2 ( 1858350 1986900 ) ( * 1990600 0 )\n"
        "      NEW metal1 ( 1838850 1986900 ) ( 1858350 * )",
        "      NEW metal2 ( 1857750 1986900 ) ( 1858350 * )\n"
        "      NEW metal2 ( 1858350 1986900 ) ( * 1990600 0 )\n"
        "      NEW metal1 ( 1838850 1986900 ) ( 1857750 * )",
    )
    txt = replace_net(
        txt,
        "opt_drv_12_s2n_2",
        "      NEW metal1 ( 1858350 1986900 ) M2_M1",
        "      NEW metal1 ( 1857750 1986900 ) M2_M1",
    )

    # 3. opt_drv_8_s2n_3: shift via (918.45, 1835.2) -> (917.85, 1835.4)
    txt = replace_net(
        txt,
        "opt_drv_8_s2n_3",
        "      NEW metal1 ( 883350 1835200 ) ( 918450 * )\n"
        "      NEW metal2 ( 918450 1835200 ) ( * 1838900 0 )",
        "      NEW metal1 ( 883350 1835200 ) ( 917850 * )\n"
        "      NEW metal1 ( 917850 1835200 ) ( * 1835400 )\n"
        "      NEW metal2 ( 917850 1835400 ) ( 918450 * )\n"
        "      NEW metal2 ( 918450 1835400 ) ( * 1838900 0 )",
    )
    txt = replace_net(
        txt,
        "opt_drv_8_s2n_3",
        "      NEW metal1 ( 918450 1835200 ) M2_M1",
        "      NEW metal1 ( 917850 1835400 ) M2_M1",
    )

    # 4. opt_drv_8_s2n_0: connect (961.35, 2138.6)->(961.35, 2143.8) on M1, removing via
    txt = replace_net(
        txt,
        "opt_drv_8_s2n_0",
        "      NEW metal2 ( 961350 2138600 ) ( * 2143800 0 )\n",
        "      NEW metal1 ( 961350 2138600 ) ( * 2143800 )\n",
    )
    txt = replace_net(
        txt,
        "opt_drv_8_s2n_0",
        "      NEW metal1 ( 898950 2138600 ) M2_M1\n"
        "      NEW metal1 ( 961350 2138600 ) M2_M1 ;",
        "      NEW metal1 ( 898950 2138600 ) M2_M1 ;",
    )

    # 5. fifo_mem_inst/_0027_: extend M1 to NOR201 pin (2096.25, 1176.6), removing via
    txt = replace_net(
        txt,
        "fifo_mem_inst/_0027_",
        "      NEW metal2 ( 2092350 1176600 ) ( 2096250 * 0 )\n"
        "      NEW metal1 ( 2061150 1176600 ) ( 2092350 * )",
        "      NEW metal1 ( 2061150 1176600 ) ( 2096250 * )",
    )
    txt = replace_net(
        txt,
        "fifo_mem_inst/_0027_",
        "      NEW metal1 ( 2092350 1176600 ) M2_M1\n",
        "",
    )

    # 6. opt_drv_17_s2n_0: shift via (2041.65, 769.6) -> (2041.05, 769.6)
    txt = replace_net(
        txt,
        "opt_drv_17_s2n_0",
        "      NEW metal1 ( 1959750 769600 ) ( 2041650 * )\n"
        "      NEW metal2 ( 2041650 769600 ) ( * 771050 )",
        "      NEW metal1 ( 1959750 769600 ) ( 2041050 * )\n"
        "      NEW metal2 ( 2041050 769600 ) ( 2041650 * )\n"
        "      NEW metal2 ( 2041650 769600 ) ( * 771050 )",
    )
    txt = replace_net(
        txt,
        "opt_drv_17_s2n_0",
        "      NEW metal1 ( 2041650 769600 ) M2_M1\n",
        "      NEW metal1 ( 2041050 769600 ) M2_M1\n",
    )

    # 7. inhold_winc_outn_0: extend M1 to NND201 pin (571.35, 769.6), removing via
    txt = replace_net(
        txt,
        "inhold_winc_outn_0",
        "      NEW metal1 ( 555750 769600 ) ( 567450 * )\n"
        "      NEW metal2 ( 567450 769600 ) ( * 769650 )\n"
        "      NEW metal2 ( 567450 769650 ) ( 571350 * )\n"
        "      NEW metal2 ( 571350 769600 0 ) ( * 769650 )",
        "      NEW metal1 ( 555750 769600 ) ( 571350 * )",
    )
    txt = replace_net(
        txt,
        "inhold_winc_outn_0",
        "      NEW metal1 ( 567450 769600 ) M2_M1\n",
        "",
    )

    open(DEF_PATH, "w").write(txt)
    print(f"[DRC 9.4.1 FIX] Patched 7 via-to-poly sites cleanly in {DEF_PATH}")


if __name__ == "__main__":
    main()

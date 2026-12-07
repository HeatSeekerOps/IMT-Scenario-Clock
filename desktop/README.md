# Desktop version (Excel)

`assets/desktop/IMT-Scenario-Clock.xlsm` is the Windows Excel version of the
scenario clock. It is bundled in the app (Setup → Desktop version, or the JOIN
panel → *Send Excel version*) so a lead instructor can email or share it to the
classroom computer.

It shows the same join QR code as the app, so coaches' phones can follow the
workbook's scenario clock, stopwatch and timers.

## Sources

| File | Purpose |
|---|---|
| `vba/ClockEngine.bas` | Clock engine: scenario clock, stopwatch, timers, presentation mode, USNO NTP sync |
| `vba/ShareQR.bas` | Join QR code: snapshot JSON, stored-DEFLATE + base64url, QR encoder, BMP picture |
| `build_workbook.py` | Builds the workbook layout (XlsxWriter) and embeds the VBA project |
| `make_vba.py`, `ovba_compress.py` | Compile the `.bas` sources into `vbaProject.bin` (MS-OVBA) |
| `qr_ref.py` | Reference QR encoder used to verify the VBA port |

## Rebuilding

```bash
pip install xlsxwriter ms_ovba ms_cfb ms_ovba_compression ms_ovba_crypto
mkdir -p vba_build && cp vba/*.bas vba_build/
# blank document modules (ThisWorkbook, Sheet1-3) are taken from the ms_ovba package
python make_vba.py vba_build
python build_workbook.py vba_build/vbaProject.bin ../assets/desktop/IMT-Scenario-Clock.xlsm
```

If Excel ever drops the macros, import both `.bas` files into the workbook
(Alt+F11 → File → Import File).

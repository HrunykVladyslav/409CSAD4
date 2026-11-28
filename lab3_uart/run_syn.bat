@echo off
rem Синтез UART для Lattice iCE40-HX8K: ресурси (Yosys) і Fmax (nextpnr)
rem Використання: run_syn.bat [uart_top | uart_tx | uart_rx]   (за замовчуванням uart_top)
chcp 65001 >nul
set TOP=%1
if "%TOP%"=="" set TOP=uart_top
cd /d "%~dp0syn"
yosys -q -p "read_verilog ../rtl/uart_tx.v ../rtl/uart_rx.v ../rtl/uart_top.v; synth_ice40 -top %TOP% -json %TOP%.json; tee -o %TOP%_stat.txt stat" || goto :err
type %TOP%_stat.txt
nextpnr-ice40 --hx8k --package ct256 --json %TOP%.json --freq 50 --asc %TOP%.asc 2> %TOP%_pnr.log || goto :err
findstr /C:"ICESTORM_LC" /C:"Max frequency" %TOP%_pnr.log
goto :eof
:err
echo ПОМИЛКА: перевірте, що консоль відкрита через start.bat OSS CAD Suite
pause

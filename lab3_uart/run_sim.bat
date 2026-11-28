@echo off
rem Симуляція UART: компіляція, запуск тестбенча, відкриття GTKWave
rem Запускати з консолі OSS CAD Suite (start.bat), щоб iverilog/gtkwave були в PATH
chcp 65001 >nul
cd /d "%~dp0sim"
iverilog -g2005 -Wall -o tb ..\tb\tb_uart.v ..\rtl\uart_tx.v ..\rtl\uart_rx.v || goto :err
vvp -n tb || goto :err
start "" gtkwave tb_uart.vcd tb_uart.gtkw
goto :eof
:err
echo ПОМИЛКА: перевірте, що консоль відкрита через start.bat OSS CAD Suite
pause

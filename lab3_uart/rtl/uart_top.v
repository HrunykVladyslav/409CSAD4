//------------------------------------------------------------------------------
// Модуль   : uart_top
// Опис     : Верхній рівень для синтезу: передавач і приймач UART
//            з незалежними лініями TxD / RxD.
// Мова     : Verilog-2001
// Варіант  : 4 (UART, Verilog)
//------------------------------------------------------------------------------
`timescale 1ns/1ps

module uart_top #(
    parameter integer CLK_FREQ = 50_000_000,
    parameter integer BAUD     = 115_200
)(
    input  wire       clk,
    input  wire       rst,
    // передавач
    input  wire       tx_start,
    input  wire [7:0] tx_data,
    output wire       txd,
    output wire       tx_busy,
    output wire       tx_done,
    // приймач
    input  wire       rxd,
    output wire [7:0] rx_data,
    output wire       rx_valid,
    output wire       frame_err,
    output wire       rx_busy
);

    uart_tx #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) u_tx (
        .clk(clk), .rst(rst), .tx_start(tx_start), .tx_data(tx_data),
        .tx(txd), .tx_busy(tx_busy), .tx_done(tx_done)
    );

    uart_rx #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) u_rx (
        .clk(clk), .rst(rst), .rx(rxd), .rx_data(rx_data),
        .rx_valid(rx_valid), .frame_err(frame_err), .rx_busy(rx_busy)
    );

endmodule

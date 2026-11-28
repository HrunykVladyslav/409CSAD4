//------------------------------------------------------------------------------
// Модуль   : uart_rx
// Опис     : Приймач UART (Rx) кадру 8N1.
//            Вхід rx проходить через двотригерний синхронізатор.
//            Спад лінії в стані спокою вважається початком старт-біта.
//            Через половину біта старт-біт перевіряється повторно
//            (захист від завад), далі кожен біт даних і стоп-біт
//            зчитуються в СЕРЕДИНІ свого інтервалу (через CLKS_PER_BIT
//            тактів). Якщо стоп-біт = 0, виставляється frame_err.
// Мова     : Verilog-2001
// Варіант  : 4 (UART, Verilog)
//------------------------------------------------------------------------------
`timescale 1ns/1ps

module uart_rx #(
    parameter integer CLK_FREQ = 50_000_000,   // системна тактова частота, Гц
    parameter integer BAUD     = 115_200       // баудова швидкість, біт/с
)(
    input  wire       clk,        // системний такт
    input  wire       rst,        // синхронне скидання, активний 1
    input  wire       rx,         // послідовний вхід RxD (асинхронний)
    output reg  [7:0] rx_data,    // прийнятий байт
    output reg        rx_valid,   // імпульс (1 такт): прийнято коректний байт
    output reg        frame_err,  // імпульс (1 такт): помилка кадру (стоп-біт = 0)
    output wire       rx_busy     // 1 = триває прийом кадру
);

    localparam integer CLKS_PER_BIT  = CLK_FREQ / BAUD;         // 434
    localparam integer HALF_BIT      = CLKS_PER_BIT / 2;        // 217
    localparam integer CNT_W         = $clog2(CLKS_PER_BIT);

    // Стани скінченного автомата приймача
    localparam [1:0] S_IDLE  = 2'd0,   // очікування спаду лінії
                     S_START = 2'd1,   // перевірка старт-біта в його середині
                     S_DATA  = 2'd2,   // прийом 8 біт даних
                     S_STOP  = 2'd3;   // перевірка стоп-біта

    // Двотригерний синхронізатор асинхронного входу (захист від метастабільності)
    reg rx_meta = 1'b1, rx_sync = 1'b1;
    always @(posedge clk) begin
        rx_meta <= rx;
        rx_sync <= rx_meta;
    end

    reg [1:0]       state   = S_IDLE;
    reg [CNT_W-1:0] clk_cnt = 0;       // лічильник тактів усередині біта
    reg [2:0]       bit_idx = 0;       // номер біта даних
    reg [7:0]       shreg   = 0;       // зсувний регістр прийому

    assign rx_busy = (state != S_IDLE);

    always @(posedge clk) begin
        if (rst) begin
            state     <= S_IDLE;
            clk_cnt   <= 0;
            bit_idx   <= 0;
            shreg     <= 0;
            rx_data   <= 0;
            rx_valid  <= 1'b0;
            frame_err <= 1'b0;
        end else begin
            rx_valid  <= 1'b0;
            frame_err <= 1'b0;

            case (state)
                S_IDLE: begin
                    clk_cnt <= 0;
                    if (rx_sync == 1'b0)           // спад: можливий старт-біт
                        state <= S_START;
                end

                S_START: begin
                    if (clk_cnt == HALF_BIT - 1) begin
                        clk_cnt <= 0;
                        if (rx_sync == 1'b0) begin // у середині старт-біта лінія = 0
                            bit_idx <= 0;
                            state   <= S_DATA;
                        end else
                            state   <= S_IDLE;     // це була завада
                    end else
                        clk_cnt <= clk_cnt + 1'b1;
                end

                S_DATA: begin
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt <= 0;
                        // середина біта: записуємо його (LSB приходить першим)
                        shreg <= {rx_sync, shreg[7:1]};
                        if (bit_idx == 3'd7)
                            state <= S_STOP;
                        else
                            bit_idx <= bit_idx + 1'b1;
                    end else
                        clk_cnt <= clk_cnt + 1'b1;
                end

                S_STOP: begin
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt <= 0;
                        state   <= S_IDLE;
                        if (rx_sync == 1'b1) begin // коректний стоп-біт
                            rx_data  <= shreg;
                            rx_valid <= 1'b1;
                        end else
                            frame_err <= 1'b1;     // стоп-біт = 0: помилка кадру
                    end else
                        clk_cnt <= clk_cnt + 1'b1;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

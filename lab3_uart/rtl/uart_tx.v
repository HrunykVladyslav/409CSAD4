//------------------------------------------------------------------------------
// Модуль   : uart_tx
// Опис     : Передавач UART (Tx). Формує кадр 8N1:
//            1 старт-біт (0), 8 біт даних (молодшим бітом вперед),
//            1 стоп-біт (1). У стані спокою лінія tx = 1.
//            Тривалість одного біта задається дільником частоти:
//            CLKS_PER_BIT = CLK_FREQ / BAUD (50 МГц / 115200 = 434 такти).
// Мова     : Verilog-2001
// Варіант  : 4 (UART, Verilog)
//------------------------------------------------------------------------------
`timescale 1ns/1ps

module uart_tx #(
    parameter integer CLK_FREQ = 50_000_000,   // системна тактова частота, Гц
    parameter integer BAUD     = 115_200       // баудова швидкість, біт/с
)(
    input  wire       clk,        // системний такт
    input  wire       rst,        // синхронне скидання, активний 1
    input  wire       tx_start,   // імпульс запуску передачі (1 такт)
    input  wire [7:0] tx_data,    // байт для передачі
    output reg        tx,         // послідовний вихід TxD
    output wire       tx_busy,    // 1 = триває передача кадру
    output reg        tx_done     // імпульс (1 такт) після стоп-біта
);

    // Кількість системних тактів на один біт UART
    localparam integer CLKS_PER_BIT = CLK_FREQ / BAUD;          // 434
    localparam integer CNT_W        = $clog2(CLKS_PER_BIT);     // розрядність лічильника

    // Стани скінченного автомата передавача
    localparam [1:0] S_IDLE  = 2'd0,   // лінія в 1, очікування tx_start
                     S_START = 2'd1,   // видача старт-біта (0)
                     S_DATA  = 2'd2,   // видача 8 біт даних
                     S_STOP  = 2'd3;   // видача стоп-біта (1)

    reg [1:0]       state   = S_IDLE;
    reg [CNT_W-1:0] clk_cnt = 0;       // дільник частоти: такти всередині біта
    reg [2:0]       bit_idx = 0;       // номер поточного біта даних (0..7)
    reg [7:0]       shreg   = 0;       // зсувний регістр даних

    // Строб кінця біта: лічильник дійшов до CLKS_PER_BIT-1
    wire bit_end = (clk_cnt == CLKS_PER_BIT - 1);

    assign tx_busy = (state != S_IDLE);

    always @(posedge clk) begin
        if (rst) begin
            state   <= S_IDLE;
            clk_cnt <= 0;
            bit_idx <= 0;
            shreg   <= 0;
            tx      <= 1'b1;           // лінія UART у спокої = 1
            tx_done <= 1'b0;
        end else begin
            tx_done <= 1'b0;           // за замовчуванням імпульс знятий

            // Дільник частоти працює лише під час передачі кадру
            if (state == S_IDLE || bit_end)
                clk_cnt <= 0;
            else
                clk_cnt <= clk_cnt + 1'b1;

            case (state)
                S_IDLE: begin
                    tx <= 1'b1;
                    if (tx_start) begin
                        shreg <= tx_data;   // фіксуємо байт на час передачі
                        tx    <= 1'b0;      // одразу починаємо старт-біт
                        state <= S_START;
                    end
                end

                S_START: begin
                    if (bit_end) begin
                        tx      <= shreg[0];    // перший біт даних (LSB)
                        bit_idx <= 0;
                        state   <= S_DATA;
                    end
                end

                S_DATA: begin
                    if (bit_end) begin
                        if (bit_idx == 3'd7) begin
                            tx    <= 1'b1;      // стоп-біт
                            state <= S_STOP;
                        end else begin
                            bit_idx <= bit_idx + 1'b1;
                            tx      <= shreg[bit_idx + 1'b1];
                        end
                    end
                end

                S_STOP: begin
                    if (bit_end) begin
                        tx_done <= 1'b1;        // кадр передано
                        state   <= S_IDLE;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

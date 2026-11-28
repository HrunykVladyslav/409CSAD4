//------------------------------------------------------------------------------
// Тестбенч : tb_uart
// Опис     : Самоперевірний тестбенч передавача та приймача UART.
//            - генерує такт 50 МГц і сигнал скидання;
//            - T1..T5: передача байтів через uart_tx з петлею TxD -> RxD
//              (loopback) і перевірка байта, прийнятого uart_rx;
//            - T6: зовнішній пристрій (поведінкова модель) надсилає байт
//              на RxD з ідеальною тривалістю біта 1/115200 с;
//            - T7: зовнішній пристрій надсилає кадр зі стоп-бітом = 0,
//              очікується помилка кадру frame_err;
//            - T8: вимірювання тривалості біта на виході TxD.
// Мова     : Verilog-2001
// Варіант  : 4 (UART, Verilog)
//------------------------------------------------------------------------------
`timescale 1ns/1ps

module tb_uart;

    localparam integer CLK_FREQ = 50_000_000;
    localparam integer BAUD     = 115_200;
    localparam real    CLK_PER  = 20.0;                  // 50 МГц -> 20 нс
    localparam real    BIT_NS   = 1.0e9 / BAUD;          // 8680.56 нс (ідеальний біт)

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        tx_start = 1'b0;
    reg  [7:0] tx_data  = 8'h00;
    wire       txd, tx_busy, tx_done;
    wire [7:0] rx_data;
    wire       rx_valid, frame_err, rx_busy;

    // Лінія RxD: або петля з TxD, або зовнішній пристрій
    reg        use_ext  = 1'b0;
    reg        ext_line = 1'b1;
    wire       rxd = use_ext ? ext_line : txd;

    integer errors = 0;

    // Внутрішні сигнали автоматів (для наочності на часових діаграмах)
    wire [1:0] tx_state   = dut_tx.state;     // 0 IDLE, 1 START, 2 DATA, 3 STOP
    wire [2:0] tx_bit_idx = dut_tx.bit_idx;
    wire [8:0] tx_clk_cnt = dut_tx.clk_cnt;
    wire [1:0] rx_state   = dut_rx.state;     // 0 IDLE, 1 START, 2 DATA, 3 STOP
    wire [2:0] rx_bit_idx = dut_rx.bit_idx;
    wire [7:0] rx_shreg   = dut_rx.shreg;
    wire       rx_sync    = dut_rx.rx_sync;

    // Генерація такту 50 МГц
    always #(CLK_PER/2) clk = ~clk;

    uart_tx #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) dut_tx (
        .clk(clk), .rst(rst), .tx_start(tx_start), .tx_data(tx_data),
        .tx(txd), .tx_busy(tx_busy), .tx_done(tx_done)
    );

    uart_rx #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) dut_rx (
        .clk(clk), .rst(rst), .rx(rxd), .rx_data(rx_data),
        .rx_valid(rx_valid), .frame_err(frame_err), .rx_busy(rx_busy)
    );

    // Фіксація подій приймача
    reg [7:0] got_data;
    reg       got_valid, got_ferr;
    always @(posedge clk) begin
        if (rx_valid)  begin got_valid <= 1'b1; got_data <= rx_data; end
        if (frame_err) got_ferr <= 1'b1;
    end

    task clear_flags;
        begin got_valid = 1'b0; got_ferr = 1'b0; got_data = 8'hxx; end
    endtask

    task check(input cond, input [8*48-1:0] msg);
        begin
            if (cond) $display("@%0t PASS: %0s", $time, msg);
            else begin $display("@%0t FAIL: %0s", $time, msg); errors = errors + 1; end
        end
    endtask

    // Передача байта через uart_tx (петля на uart_rx)
    task send_tx(input [7:0] b);
        begin
            @(posedge clk); tx_data <= b; tx_start <= 1'b1;
            @(posedge clk); tx_start <= 1'b0;
            @(posedge tx_done);
            repeat (CLK_FREQ / BAUD) @(posedge clk);   // запас на завершення Rx
        end
    endtask

    // Поведінкова модель зовнішнього пристрою: кадр на лінію RxD
    task ext_send(input [7:0] b, input stop_bit);
        integer i;
        begin
            ext_line = 1'b0; #(BIT_NS);                     // старт-біт
            for (i = 0; i < 8; i = i + 1) begin
                ext_line = b[i]; #(BIT_NS);                 // біти даних, LSB першим
            end
            ext_line = stop_bit; #(BIT_NS);                 // стоп-біт
            ext_line = 1'b1; #(2*BIT_NS);                   // пауза
        end
    endtask

    real t_fall, t_rise, bit_meas;

    initial begin
        $timeformat(-9, 0, " ns", 10);
        $dumpfile("tb_uart.vcd");
        $dumpvars(0, tb_uart);

        // Скидання
        repeat (5) @(posedge clk);
        rst = 1'b0;
        repeat (5) @(posedge clk);

        // T1..T5: петля Tx -> Rx
        clear_flags; send_tx(8'h55);
        check(got_valid && got_data == 8'h55, "T1 loopback 0x55: rx_data = 0x55");
        clear_flags; send_tx(8'hA5);
        check(got_valid && got_data == 8'hA5, "T2 loopback 0xA5: rx_data = 0xA5");
        clear_flags; send_tx(8'h00);
        check(got_valid && got_data == 8'h00, "T3 loopback 0x00: rx_data = 0x00");
        clear_flags; send_tx(8'hFF);
        check(got_valid && got_data == 8'hFF, "T4 loopback 0xFF: rx_data = 0xFF");
        clear_flags; send_tx(8'h04);
        check(got_valid && got_data == 8'h04, "T5 loopback 0x04 (variant): rx_data = 0x04");

        // T6: зовнішній пристрій -> Rx
        use_ext = 1'b1;
        clear_flags; ext_send(8'h3C, 1'b1);
        check(got_valid && got_data == 8'h3C, "T6 external 0x3C: rx_data = 0x3C");

        // T7: помилка кадру (стоп-біт = 0)
        clear_flags; ext_send(8'h5A, 1'b0);
        check(got_ferr && !got_valid, "T7 external stop=0: frame_err = 1");
        use_ext = 1'b0;

        // T8: вимірювання тривалості старт-біта на TxD
        fork
            send_tx(8'h01);   // 0x01: після старт-біта (0) іде біт 1 -> фронт
            begin
                @(negedge txd); t_fall = $realtime;
                @(posedge txd); t_rise = $realtime;
            end
        join
        bit_meas = t_rise - t_fall;
        $display("Measured bit time = %0.1f ns (ideal %0.1f ns), baud = %0.0f",
                 bit_meas, BIT_NS, 1.0e9 / bit_meas);
        check((bit_meas > BIT_NS*0.98) && (bit_meas < BIT_NS*1.02),
              "T8 TxD bit time within 2% of 1/115200 s");

        if (errors == 0) $display("=== ALL TESTS PASSED ===");
        else             $display("=== %0d TEST(S) FAILED ===", errors);
        $finish;
    end

endmodule

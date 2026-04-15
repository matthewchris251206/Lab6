`timescale 1ns/1ps

`define CYCLE_TIME 10.0 //ns, modify according to your design
`define MAX_CYCLE 150000000 // adjust if you need it

`ifdef syn
`include "/usr/cad/CBDK/Executable_Package/Collaterals/IP/stdcell/N16ADFP_StdCell/VERILOG/N16ADFP_StdCell.v"
`include "ccl_syn.v"
`else
`include "ccl.v"
`endif

module tb;

  localparam integer W = 256;
  localparam integer H = 256;
  localparam integer N = W*H;

  reg clk;
  reg rst;
  reg en;

  integer f_out_matrix;
  integer f_out_linear;
  integer f_cmp;
  integer bmp_fd;

  integer ii;

  // debug / legality check arrays
  integer label_seen           [0:255];
  integer visited              [0:65535];
  integer queue_mem            [0:65535];
  integer label_pixel_cnt      [0:255];
  integer label_component_cnt  [0:255];

  wire        Img_cen;
  wire [15:0] Img_addr;
  wire [31:0] Img_Q;

  wire        Ans_wen;
  wire [15:0] Ans_addr;
  wire [31:0] Ans_D;
  wire [31:0] Ans_Q;
  wire        Ans_cen;

  wire done;

  always begin
    #(`CYCLE_TIME/2) clk = ~clk;
  end

  task dump_ans_matrix_to_file;
    integer xx, yy;
    begin
      f_out_matrix = $fopen("ans_matrix.txt", "w");
      if (f_out_matrix == 0) begin
        $display("Failed to open ans_matrix.txt");
        $finish;
      end

      for (yy = 0; yy < H; yy = yy + 1) begin
        for (xx = 0; xx < W; xx = xx + 1) begin
          $fwrite(f_out_matrix, "%02x ", AnsSRAM.memory[yy*W + xx][7:0]);
        end
        $fwrite(f_out_matrix, "\n");
      end

      $fclose(f_out_matrix);
    end
  endtask

  task dump_ans_linear_to_file;
    integer idx;
    integer row, col;
    begin
      f_out_linear = $fopen("ans_linear.txt", "w");
      if (f_out_linear == 0) begin
        $display("Failed to open ans_linear.txt");
        $finish;
      end

      for (idx = 0; idx < N; idx = idx + 1) begin
        row = idx / W;
        col = idx % W;
        $fdisplay(f_out_linear,
                  "addr=%05d row=%03d col=%03d value=%02x",
                  idx, row, col, AnsSRAM.memory[idx][7:0]);
      end

      $fclose(f_out_linear);
    end
  endtask

  task plot_result_bmp_color;
    integer x, y, p;
    integer row_bytes;
    integer pad_bytes;
    integer pixel_bytes;
    integer bmp_size;
    integer idx;
    integer color_idx;
    integer level;
    integer scale_num;
    reg [7:0] label_val;
    reg [7:0] max_label;
    reg [7:0] r, g, b;
    begin
      max_label = 8'd0;

      for (idx = 0; idx < N; idx = idx + 1) begin
        if (AnsSRAM.memory[idx][7:0] > max_label)
          max_label = AnsSRAM.memory[idx][7:0];
      end

      bmp_fd = $fopen("ccl_result.bmp", "wb");
      if (bmp_fd == 0) begin
        $display("Failed to open ccl_result.bmp");
        $finish;
      end

      row_bytes   = ((W*3 + 3) / 4) * 4;
      pad_bytes   = row_bytes - W*3;
      pixel_bytes = row_bytes * H;
      bmp_size    = 14 + 40 + pixel_bytes;

      // BMP file header
      $fwrite(bmp_fd, "%c%c", 8'h42, 8'h4D);
      $fwrite(bmp_fd, "%c%c%c%c",
              bmp_size[7:0], bmp_size[15:8], bmp_size[23:16], bmp_size[31:24]);
      $fwrite(bmp_fd, "%c%c%c%c", 8'h00, 8'h00, 8'h00, 8'h00);
      $fwrite(bmp_fd, "%c%c%c%c", 8'h36, 8'h00, 8'h00, 8'h00);

      // DIB header
      $fwrite(bmp_fd, "%c%c%c%c", 8'h28, 8'h00, 8'h00, 8'h00);
      $fwrite(bmp_fd, "%c%c%c%c", W[7:0], W[15:8], W[23:16], W[31:24]);
      $fwrite(bmp_fd, "%c%c%c%c", H[7:0], H[15:8], H[23:16], H[31:24]);
      $fwrite(bmp_fd, "%c%c", 8'h01, 8'h00);
      $fwrite(bmp_fd, "%c%c", 8'h18, 8'h00);
      $fwrite(bmp_fd, "%c%c%c%c", 8'h00, 8'h00, 8'h00, 8'h00);
      $fwrite(bmp_fd, "%c%c%c%c",
              pixel_bytes[7:0], pixel_bytes[15:8], pixel_bytes[23:16], pixel_bytes[31:24]);
      $fwrite(bmp_fd, "%c%c%c%c", 8'h13, 8'h0B, 8'h00, 8'h00);
      $fwrite(bmp_fd, "%c%c%c%c", 8'h13, 8'h0B, 8'h00, 8'h00);
      $fwrite(bmp_fd, "%c%c%c%c", 8'h00, 8'h00, 8'h00, 8'h00);
      $fwrite(bmp_fd, "%c%c%c%c", 8'h00, 8'h00, 8'h00, 8'h00);

      for (y = H-1; y >= 0; y = y - 1) begin
        for (x = 0; x < W; x = x + 1) begin
          label_val = AnsSRAM.memory[y*W + x][7:0];

          if (label_val == 8'h00) begin
            r = 8'h00;
            g = 8'h00;
            b = 8'h00;
          end
          else begin
            color_idx = (label_val - 1) % 7;
            level     = (label_val - 1) / 7;

            if (level == 0)
              scale_num = 10;
            else if (level == 1)
              scale_num = 7;
            else
              scale_num = 4;

            case (color_idx)
              0: begin r = (8'd255 * scale_num) / 10; g = 8'd0;                    b = 8'd0;                    end
              1: begin r = (8'd255 * scale_num) / 10; g = (8'd140 * scale_num) / 10; b = 8'd0;                 end
              2: begin r = (8'd255 * scale_num) / 10; g = (8'd255 * scale_num) / 10; b = 8'd0;                 end
              3: begin r = 8'd0;                    g = (8'd200 * scale_num) / 10; b = 8'd0;                   end
              4: begin r = 8'd0;                    g = 8'd0;                    b = (8'd255 * scale_num) / 10; end
              5: begin r = (8'd75 * scale_num) / 10;  g = 8'd0;                    b = (8'd130 * scale_num) / 10; end
              default: begin
                r = (8'd148 * scale_num) / 10;
                g = 8'd0;
                b = (8'd211 * scale_num) / 10;
              end
            endcase
          end

          $fwrite(bmp_fd, "%c%c%c", b, g, r);
        end

        for (p = 0; p < pad_bytes; p = p + 1) begin
          $fwrite(bmp_fd, "%c", 8'h00);
        end
      end

      $fclose(bmp_fd);
      $display("CCL repeated-rainbow BMP has been dumped to ccl_result.bmp");
      $display("Max label = %0d", max_label);
    end
  endtask

  task compare_with_golden;
    reg [7:0] got;
    reg [7:0] golden;
    reg       got_fg;
    reg       golden_fg;

    integer row, col;
    integer idx;

    integer mask_match_cnt;
    integer mask_mismatch_cnt;
    integer mask_fp_cnt;
    integer mask_fn_cnt;
    real    mask_accuracy;

    integer shown_mask_err;

    integer unique_label_cnt;
    integer label_gap_cnt;
    integer split_label_cnt;
    integer bfs_component_cnt;

    integer q_head, q_tail;
    integer cur, nbr;
    integer r, c;
    integer cur_label;

    integer small_label_cnt;
    integer shown_small_label;
    integer shown_split_label;

    integer pass_mask;
    integer pass_ccl;
    integer overall_pass;
    integer err;

    begin
      mask_match_cnt    = 0;
      mask_mismatch_cnt = 0;
      mask_fp_cnt       = 0;
      mask_fn_cnt       = 0;
      shown_mask_err    = 0;

      unique_label_cnt  = 0;
      label_gap_cnt     = 0;
      split_label_cnt   = 0;
      bfs_component_cnt = 0;

      small_label_cnt   = 0;
      shown_small_label = 0;
      shown_split_label = 0;

      err               = 0;

      for (idx = 0; idx < 256; idx = idx + 1) begin
        label_seen[idx]          = 0;
        label_pixel_cnt[idx]     = 0;
        label_component_cnt[idx] = 0;
      end

      for (idx = 0; idx < N; idx = idx + 1) begin
        visited[idx] = 0;
      end

      f_cmp = $fopen("compare_report.txt", "w");
      if (f_cmp == 0) begin
        $display("Failed to open compare_report.txt");
        $finish;
      end

      $fdisplay(f_cmp, "===== Compare Rule =====");
      $fdisplay(f_cmp, "Level 1: MASK compare");
      $fdisplay(f_cmp, "  foreground = (label != 0)");
      $fdisplay(f_cmp, "  background = (label == 0)");
      $fdisplay(f_cmp, "  pass if mask accuracy >= 97%%");
      $fdisplay(f_cmp, "");
      $fdisplay(f_cmp, "Level 2: CCL legality check using AnsSRAM only");
      $fdisplay(f_cmp, "  require exactly 21 unique non-zero labels");
      $fdisplay(f_cmp, "  labels must be consecutive from 1 to 21");
      $fdisplay(f_cmp, "  each label must form exactly one 4-connected component");
      $fdisplay(f_cmp, "  debug: report split labels");
      $fdisplay(f_cmp, "");

      // ------------------------------------------------------------
      // Level 1: MASK compare
      // ------------------------------------------------------------
      for (ii = 0; ii < N; ii = ii + 1) begin
        got    = AnsSRAM.memory[ii][7:0];
        golden = GoldenROM.memory[ii][7:0];

        row = ii / W;
        col = ii % W;

        got_fg    = (got    != 8'h00);
        golden_fg = (golden != 8'h00);

        if (got_fg == golden_fg) begin
          mask_match_cnt = mask_match_cnt + 1;
        end
        else begin
          mask_mismatch_cnt = mask_mismatch_cnt + 1;

          if (got_fg && !golden_fg)
            mask_fp_cnt = mask_fp_cnt + 1;
          else if (!got_fg && golden_fg)
            mask_fn_cnt = mask_fn_cnt + 1;

          if (shown_mask_err < 50) begin
            $display("MASK_MISMATCH addr=%05d row=%03d col=%03d",
                     ii, row, col);
            $fdisplay(f_cmp,
                      "MASK_MISMATCH addr=%05d row=%03d col=%03d",
                      ii, row, col);
            shown_mask_err = shown_mask_err + 1;
          end
        end
      end

      mask_accuracy = (mask_match_cnt * 1.0) / N;

      if (mask_accuracy >= 0.97)
        pass_mask = 1;
      else
        pass_mask = 0;

      // ------------------------------------------------------------
      // Level 2: CCL legality check from AnsSRAM only
      // ------------------------------------------------------------
      if (pass_mask) begin

        // count unique labels and pixels per label
        for (ii = 0; ii < N; ii = ii + 1) begin
          got = AnsSRAM.memory[ii][7:0];
          if (got != 8'h00) begin
            label_seen[got] = 1;
            label_pixel_cnt[got] = label_pixel_cnt[got] + 1;
          end
        end

        unique_label_cnt = 0;
        for (idx = 1; idx <= 255; idx = idx + 1) begin
          if (label_seen[idx] == 1)
            unique_label_cnt = unique_label_cnt + 1;
        end

        // check consecutive labels 1~21
        for (idx = 1; idx <= 21; idx = idx + 1) begin
          if (label_seen[idx] == 0)
            label_gap_cnt = label_gap_cnt + 1;
        end

        for (idx = 22; idx <= 255; idx = idx + 1) begin
          if (label_seen[idx] == 1)
            label_gap_cnt = label_gap_cnt + 1;
        end

        // BFS / flood fill: each label must form exactly one 4-connected component
        for (ii = 0; ii < N; ii = ii + 1) begin
          if ((AnsSRAM.memory[ii][7:0] != 8'h00) && (visited[ii] == 0)) begin
            cur_label = AnsSRAM.memory[ii][7:0];
            bfs_component_cnt = bfs_component_cnt + 1;
            label_component_cnt[cur_label] = label_component_cnt[cur_label] + 1;

            q_head = 0;
            q_tail = 0;
            queue_mem[q_tail] = ii;
            q_tail = q_tail + 1;
            visited[ii] = 1;

            while (q_head < q_tail) begin
              cur = queue_mem[q_head];
              q_head = q_head + 1;

              r = cur / W;
              c = cur % W;

              // up
              if (r > 0) begin
                nbr = cur - W;
                if ((visited[nbr] == 0) && (AnsSRAM.memory[nbr][7:0] == cur_label)) begin
                  visited[nbr] = 1;
                  queue_mem[q_tail] = nbr;
                  q_tail = q_tail + 1;
                end
              end

              // down
              if (r < H-1) begin
                nbr = cur + W;
                if ((visited[nbr] == 0) && (AnsSRAM.memory[nbr][7:0] == cur_label)) begin
                  visited[nbr] = 1;
                  queue_mem[q_tail] = nbr;
                  q_tail = q_tail + 1;
                end
              end

              // left
              if (c > 0) begin
                nbr = cur - 1;
                if ((visited[nbr] == 0) && (AnsSRAM.memory[nbr][7:0] == cur_label)) begin
                  visited[nbr] = 1;
                  queue_mem[q_tail] = nbr;
                  q_tail = q_tail + 1;
                end
              end

              // right
              if (c < W-1) begin
                nbr = cur + 1;
                if ((visited[nbr] == 0) && (AnsSRAM.memory[nbr][7:0] == cur_label)) begin
                  visited[nbr] = 1;
                  queue_mem[q_tail] = nbr;
                  q_tail = q_tail + 1;
                end
              end
            end
          end
        end

        if (bfs_component_cnt != unique_label_cnt)
          split_label_cnt = 1;
        else
          split_label_cnt = 0;

        // debug report: each label info
        for (idx = 1; idx <= 255; idx = idx + 1) begin
          if (label_seen[idx] == 1) begin
            $display("LABEL_USED: label=%0d pixels=%0d components=%0d",
                     idx, label_pixel_cnt[idx], label_component_cnt[idx]);
            $fdisplay(f_cmp, "LABEL_USED: label=%0d pixels=%0d components=%0d",
                      idx, label_pixel_cnt[idx], label_component_cnt[idx]);
            /*
            if (label_pixel_cnt[idx] <= 3) begin
              small_label_cnt = small_label_cnt + 1;
              if (shown_small_label < 50) begin
                $display("SMALL_LABEL: label=%0d pixels=%0d",
                         idx, label_pixel_cnt[idx]);
                $fdisplay(f_cmp, "SMALL_LABEL: label=%0d pixels=%0d",
                          idx, label_pixel_cnt[idx]);
                shown_small_label = shown_small_label + 1;
              end
            end
            */

            if (label_component_cnt[idx] > 1) begin
              if (shown_split_label < 50) begin
                $display("SPLIT_LABEL: label=%0d components=%0d pixels=%0d",
                         idx, label_component_cnt[idx], label_pixel_cnt[idx]);
                $fdisplay(f_cmp, "SPLIT_LABEL: label=%0d components=%0d pixels=%0d",
                          idx, label_component_cnt[idx], label_pixel_cnt[idx]);
                shown_split_label = shown_split_label + 1;
              end
            end
          end
        end

        if ((unique_label_cnt == 21) &&
            (label_gap_cnt == 0) &&
            (split_label_cnt == 0))
          pass_ccl = 1;
        else
          pass_ccl = 0;

      end
      else begin
        pass_ccl = 0;
      end

      overall_pass = pass_mask && pass_ccl;
      err = mask_mismatch_cnt + label_gap_cnt + split_label_cnt + (unique_label_cnt != 21);

      // ------------------------------------------------------------
      // Summary
      // ------------------------------------------------------------
      $display("============================================================");
      $display("Level 1: MASK comparison");
      $display("Mask match count          : %0d", mask_match_cnt);
      $display("Mask mismatch count       : %0d", mask_mismatch_cnt);
      //$display("Mask false positive       : %0d", mask_fp_cnt);
      //$display("Mask false negative       : %0d", mask_fn_cnt);
      $display("Mask accuracy             : %0f %%", mask_accuracy * 100.0);
      $display("Mask PASS                 : %0d", pass_mask);
      $display("------------------------------------------------------------");
      $display("Level 2: CCL legality");
      $display("Unique nonzero labels     : %0d", unique_label_cnt);
      $display("Label gap count           : %0d", label_gap_cnt);
      $display("BFS component count       : %0d", bfs_component_cnt);
      $display("Split-label flag          : %0d", split_label_cnt);
      //$display("Small label count         : %0d", small_label_cnt);
      $display("CCL PASS                  : %0d", pass_ccl);
      $display("------------------------------------------------------------");
      $display("Overall PASS              : %0d", overall_pass);
      $display("============================================================");

      $fdisplay(f_cmp, "============================================================");
      $fdisplay(f_cmp, "Level 1: MASK comparison");
      $fdisplay(f_cmp, "Mask match count          : %0d", mask_match_cnt);
      $fdisplay(f_cmp, "Mask mismatch count       : %0d", mask_mismatch_cnt);
      //$fdisplay(f_cmp, "Mask false positive       : %0d", mask_fp_cnt);
      //$fdisplay(f_cmp, "Mask false negative       : %0d", mask_fn_cnt);
      $fdisplay(f_cmp, "Mask accuracy             : %0f %%", mask_accuracy * 100.0);
      $fdisplay(f_cmp, "Mask PASS                 : %0d", pass_mask);
      $fdisplay(f_cmp, "------------------------------------------------------------");
      $fdisplay(f_cmp, "Level 2: CCL legality");
      $fdisplay(f_cmp, "Unique nonzero labels     : %0d", unique_label_cnt);
      $fdisplay(f_cmp, "Label gap count           : %0d", label_gap_cnt);
      $fdisplay(f_cmp, "BFS component count       : %0d", bfs_component_cnt);
      $fdisplay(f_cmp, "Split-label flag          : %0d", split_label_cnt);
      //$fdisplay(f_cmp, "Small label count         : %0d", small_label_cnt);
      $fdisplay(f_cmp, "CCL PASS                  : %0d", pass_ccl);
      $fdisplay(f_cmp, "------------------------------------------------------------");
      $fdisplay(f_cmp, "Overall PASS              : %0d", overall_pass);

      if (overall_pass) begin
        $display("-------------------------------------------------------------");
        $display("\n");
        $display(" █████╗ ██╗     ██╗         ██████╗  █████╗ ███████╗███████╗");
        $display("██╔══██╗██║     ██║         ██╔══██╗██╔══██╗██╔════╝██╔════╝");
        $display("███████║██║     ██║         ██████╔╝███████║███████╗███████╗");
        $display("██╔══██║██║     ██║         ██╔═══╝ ██╔══██║╚════██║╚════██║");
        $display("██║  ██║███████╗███████╗    ██║     ██║  ██║███████║███████║");
        $display("╚═╝  ╚═╝╚══════╝╚══════╝    ╚═╝     ╚═╝  ╚═╝╚══════╝╚══════╝");
        $display("\n");
        $display("-------------------------------------------------------------");
        $fdisplay(f_cmp, "TB RESULT : PASS");
      end
      else begin
        $display("-------------------------------------------------------------");
        $display("\n");
        $display("        ****************************               ");
        $display("        **                        **       |\\__||  ");
        $display("        **  OOPS!!                **      / X,X  | ");
        $display("        **                        **    /_____   | ");
        $display("        **  Simulation Failed!!   **   /^ ^ ^ \\  |");
        $display("        **                        **  |^ ^ ^ ^ |w| ");
        $display("        ****************************   \\m___m__|_|");
        $display("         Totally has %0d errors                     ", err);
        $display("\n");
        $display("-------------------------------------------------------------");
        $fdisplay(f_cmp, "TB RESULT : FAIL");
      end

      $fclose(f_cmp);
    end
  endtask

  initial begin
    clk = 0;
    rst = 0;
    en  = 0;

    $readmemh("lab6_gaussian.txt", ImgROM.memory);
    $readmemh("lab6_ans.txt", GoldenROM.memory);

    rst = 1;
    #(5*`CYCLE_TIME);
    rst = 0;

    en = 1;
    //@(posedge clk);
    #(1*`CYCLE_TIME);
    en = 0;

    wait(done);

    dump_ans_matrix_to_file();
    dump_ans_linear_to_file();
    plot_result_bmp_color();
    compare_with_golden();

    $display("Simulation finish");
    $display("Generated files:");
    $display("  ans_matrix.txt");
    $display("  ans_linear.txt");
    $display("  compare_report.txt");
    $display("  ccl_result.bmp");
    $finish;
  end

  `ifdef syn
  initial begin
    $sdf_annotate("ccl_syn.sdf", dut);
  end
  `endif

  initial begin
    #(`MAX_CYCLE*`CYCLE_TIME)
    $display("-------------------------------------------------------------");
    $display("-- Reach Max cycle!!!!!!");
    $display("-- Please raise DONE signal after completion");
    $display("-- Simulation terminated");
    $display("-------------------------------------------------------------");
    $finish;
  end

  initial begin
    $fsdbDumpfile("ccl.fsdb");
    $fsdbDumpvars();
    $fsdbDumpvars("+struct", "+mda", tb);
  end

  MEM32 #(.depth(N)) ImgROM(
    .clk (clk),
    .rst (1'b0),
    .A   (Img_addr),
    .CEN (Img_cen),
    .WEN (1'b1),
    .D   (32'd0),
    .Q   (Img_Q)
  );

  MEM32 #(.depth(N)) AnsSRAM(
    .clk (clk),
    .rst (rst),
    .A   (Ans_addr),
    .CEN (Ans_cen),
    .WEN (Ans_wen),
    .D   (Ans_D),
    .Q   (Ans_Q)
  );

  MEM32 #(.depth(N)) GoldenROM(
    .clk (clk),
    .rst (1'b0),
    .A   (16'd0),
    .CEN (1'b1),
    .WEN (1'b1),
    .D   (32'd0),
    .Q   ()
  );

  ccl dut (
    .clk(clk),
    .rst(rst),
    .en(en),
    .Img_cen(Img_cen),
    .Img_addr(Img_addr),
    .Img_Q(Img_Q),
    .Ans_wen(Ans_wen),
    .Ans_addr(Ans_addr),
    .Ans_D(Ans_D),
    .Ans_Q(Ans_Q),
    .Ans_cen(Ans_cen),
    .done(done)
  );

endmodule

module MEM32 #(parameter integer depth=65536) (
  input  wire                         clk,
  input  wire                         rst,
  input  wire [$clog2(depth)-1:0]     A,
  input  wire                         CEN,
  input  wire                         WEN,
  input  wire [31:0]                  D,
  output reg  [31:0]                  Q
);

  reg [$clog2(depth)-1:0] latched_A;
  reg [$clog2(depth)-1:0] latched_A_neg;

  reg [31:0] memory [0:depth-1];

  integer j;

  always @(posedge clk or posedge rst) begin
    if (rst) begin
      for (j = 0; j < depth; j = j + 1)
        memory[j] <= 32'd0;
    end
    else begin
      if (~WEN && ~CEN)
        memory[A] <= D;

      if (~CEN)
        latched_A <= A;
    end
  end

  always @(negedge clk) begin
    if (~CEN)
      latched_A_neg <= latched_A;
  end

  always @(*) begin
    if (~CEN)
      Q = memory[latched_A_neg];
    else
      Q = 32'hzzzz_zzzz;
  end

endmodule

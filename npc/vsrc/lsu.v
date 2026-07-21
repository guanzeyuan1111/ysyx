module LSU (
  input  [31:0] addr,
  input  [31:0] wdata,
  input         mem_read,
  input         mem_write,
  input         mem_byte,
  input         mem_unsigned,
  output [31:0] mem_rdata
);
  import "DPI-C" function int pmem_read(input int raddr);
  import "DPI-C" function void pmem_write(
    input int waddr, input int wdata, input byte wmask);

  reg [31:0] rdata_raw;
  reg [31:0] rdata_out;

  always @(*) begin
    if (mem_read || mem_write) begin
      rdata_raw = pmem_read(addr);
      if (mem_write) begin
        if (mem_byte) begin
          case (addr[1:0])
            2'b00: pmem_write(addr, {24'b0, wdata[7:0]}, 8'h01);
            2'b01: pmem_write(addr, {16'b0, wdata[7:0], 8'b0}, 8'h02);
            2'b10: pmem_write(addr, {8'b0, wdata[7:0], 16'b0}, 8'h04);
            2'b11: pmem_write(addr, {wdata[7:0], 24'b0}, 8'h08);
          endcase
        end else begin
          pmem_write(addr, wdata, 8'h0f);
        end
      end
    end else begin
      rdata_raw = 32'b0;
    end

    if (mem_read) begin
      if (mem_byte) begin
        case (addr[1:0])
          2'b00: rdata_out = {24'b0, rdata_raw[7:0]};
          2'b01: rdata_out = {24'b0, rdata_raw[15:8]};
          2'b10: rdata_out = {24'b0, rdata_raw[23:16]};
          2'b11: rdata_out = {24'b0, rdata_raw[31:24]};
        endcase
      end else begin
        rdata_out = rdata_raw;
      end
    end else begin
      rdata_out = 32'b0;
    end
  end

  assign mem_rdata = rdata_out;
endmodule

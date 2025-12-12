`timescale 1ns / 1ps
`default_nettype none

module top_level
  (
  input wire          clk_100mhz,
  // display leds
  output logic [15:0] led,
  // camera bus
  input wire [7:0]    camera_d, // 8 parallel data wires
  output logic        cam_xclk, // XC driving camera
  input wire          cam_hsync, // camera hsync wire
  input wire          cam_vsync, // camera vsync wire
  input wire          cam_pclk, // camera pixel clock
  inout wire          i2c_scl, // i2c inout clock
  inout wire          i2c_sda, // i2c inout data
  input wire [15:0]   sw,
  input wire [3:0]    btn,
  output logic [2:0]  rgb0,
  output logic [2:0]  rgb1,
  // seven segment
  output logic [3:0]  ss0_an,//anode control for upper four digits of seven-seg display
  output logic [3:0]  ss1_an,//anode control for lower four digits of seven-seg display
  output logic [6:0]  ss0_c, //cathode controls for the segments of upper four digits
  output logic [6:0]  ss1_c, //cathod controls for the segments of lower four digits
  // hdmi port
  output logic [2:0]  hdmi_tx_p, //hdmi output signals (positives) (blue, green, red)
  output logic [2:0]  hdmi_tx_n, //hdmi output signals (negatives) (blue, green, red)
  output logic        hdmi_clk_p, hdmi_clk_n, //differential hdmi clock
  // DDR3 ports
  inout wire [15:0]  ddr3_dq,
  inout wire [1:0]   ddr3_dqs_n,
  inout wire [1:0]   ddr3_dqs_p,
  output wire [12:0] ddr3_addr,
  output wire [2:0]  ddr3_ba,
  output wire        ddr3_ras_n,
  output wire        ddr3_cas_n,
  output wire        ddr3_we_n,
  output wire        ddr3_reset_n,
  output wire        ddr3_ck_p,
  output wire        ddr3_ck_n,
  output wire        ddr3_cke,
  output wire [1:0]  ddr3_dm,
  output wire        ddr3_odt
);

  // make rgb off
  assign rgb0 = 0;
  assign rgb1 = 0;

  // control map
  // btn[0] - system reset
  // btn[1] - toggle second profile (first profile for kmeans, second profile for game piece)
  //        - seven segment display also affected by this state
  // btn[2] - set value for thresholds and channels
  // sw[0] - camera off
  // sw[3:1] - camera mask - r,g,b,black,y,cr,cb,black
  // sw[5:4] - image display - raw, color channel, masked, pink mask over greyscale chroma
  // sw[7:6] - nothing, k means com + com, projection, magenta mask for testing
  // sw[11:8] - lower bound
  // sw[15:12] - upper bound
  // sw[0] && btn[3] - reset recognition module (silly hack to avoid occasional freezes)
  // !sw[0] && btn[3] - make move

  // Clock and Reset Signals: updated for a couple new clocks!
  logic          sys_rst_camera;
  logic          sys_rst_pixel;
  logic          sys_game;
  logic          sys_rst_recognition;
  logic          make_move;

  logic          clk_camera;
  logic          clk_pixel;
  logic          clk_5x;
  logic          clk_xc;


  logic          clk_migref;
  logic          sys_rst_migref;
  
  logic          clk_ui;
  logic          sys_rst_ui;
  
  logic          clk_100_passthrough_1;
  logic          clk_100_passthrough_2;

  logic          clk_solver;

  // clocking wizards to generate the clock speeds we need for our different domains
  // clk_camera: 200MHz, fast enough to comfortably sample the cameera's PCLK (50MHz)
  cw_hdmi_clk_wiz wizard_hdmi
    (.sysclk(clk_100_passthrough_1),
    .clk_pixel(clk_pixel),
    .clk_tmds(clk_5x),
    .reset(0));

  cw_fast_2_clk_wiz wizard_migcam(
    .clk_in1(clk_100mhz),
    .clk_camera(clk_camera),
    .clk_mig(clk_migref),
    .clk_xc(clk_xc),
    .clk_100_1(clk_100_passthrough_1),
    .clk_100_2(clk_100_passthrough_2),
    .reset(0));

  // TODO - make this faster
  cw_solver_clk_wiz wizard_solver(
    .clk_in1(clk_100_passthrough_2),
    .clk_solver(clk_solver),
    .reset(0)
  );

  // assign camera's xclk to pmod port: drive the operating clock of the camera!
  // this port also is specifically set to high drive by the XDC file.
  // set it to low when sw[0] is high to avoid overheating
  assign cam_xclk = (ctr == 10_000_000)? (!sw[0] ? clk_xc : 1'b0):clk_xc;

  // we have to flash camera initially with settings otherwise bad screen
  logic [24:0] ctr;
  always_ff @(posedge clk_xc) begin
    if(sys_rst_camera) begin
       ctr <= 0;
    end else if (ctr < 10_000_000) begin
       ctr <= ctr + 1;
    end
  end

  assign sys_rst_camera = btn[0]; //use for resetting camera side of logic
  assign sys_rst_pixel = btn[0]; //use for resetting hdmi/draw side of logic
  assign sys_rst_migref = btn[0]; //use for resetting mig logic
  assign sys_game = btn[0] || (game_over & btn[3] & btn[1]); // if game over, button 3 resets game
  assign sys_rst_recognition = btn[3] & sw[0];
  assign make_move = btn[3] & !sw[0] & !game_over;


  // video signal generator signals
  logic          hsync_hdmi;
  logic          vsync_hdmi;
  logic [10:0]   hcount_hdmi;
  logic [9:0]    vcount_hdmi;
  logic          active_draw_hdmi;
  logic          new_frame_hdmi;
  logic [5:0]    frame_count_hdmi;
  logic          nf_hdmi;

  // rgb output values
  logic [7:0]    red,green,blue;

  // ** Handling input from the camera **

  // synchronizers to prevent metastability
  logic [7:0]    camera_d_buf [1:0];
  logic          cam_hsync_buf [1:0];
  logic          cam_vsync_buf [1:0];
  logic          cam_pclk_buf [1:0];

  always_ff @(posedge clk_camera) begin
    camera_d_buf[1] <= camera_d;
    camera_d_buf[0] <= camera_d_buf[1];
    cam_pclk_buf[1] <= cam_pclk;
    cam_pclk_buf[0] <= cam_pclk_buf[1];
    cam_hsync_buf[1] <= cam_hsync;
    cam_hsync_buf[0] <= cam_hsync_buf[1];
    cam_vsync_buf[1] <= cam_vsync;
    cam_vsync_buf[0] <= cam_vsync_buf[1];
  end

  logic [10:0] camera_hcount;
  logic [9:0]  camera_vcount;
  logic [15:0] camera_pixel;
  logic        camera_valid;
  // used to pass pixel data into frame buffer
  logic [15:0] camera_mem;

  // your pixel_reconstruct module, from the exercise!
  // hook it up to buffered inputs.
  pixel_reconstruct pixel_reconstruct_inst
    (.clk_in(clk_camera),
    .rst_in(sys_rst_camera),
    .camera_pclk_in(cam_pclk_buf[0]),
    .camera_hs_in(cam_hsync_buf[0]),
    .camera_vs_in(cam_vsync_buf[0]),
    .camera_data_in(camera_d_buf[0]),
    .pixel_valid_out(camera_valid),
    .pixel_hcount_out(camera_hcount),
    .pixel_vcount_out(camera_vcount),
    .pixel_data_out(camera_pixel));

  // full-quality DRAM + AXI Stream for image storage

  // data out of DRAM frame buffer
  logic [15:0] frame_buff_dram; 
  logic [15:0] frame_buff_raw;
  assign frame_buff_raw = frame_buff_dram;
  
  logic [127:0] camera_chunk;
  logic [127:0] camera_axis_tdata;
  logic         camera_axis_tlast;
  logic         camera_axis_tready;
  logic         camera_axis_tvalid;

  // takes our 16-bit values and deserialize/stack them into 128-bit messages to write to DRAM
  // the data pipeline is designed such that we can fairly safely assume its always ready.
  stacker stacker_inst(
    .clk_in(clk_camera),
    .rst_in(sys_rst_camera),
    .pixel_tvalid(camera_valid),
    .pixel_tready(),
    .pixel_tdata(camera_pixel),
    .pixel_tlast((camera_hcount == 1279) && (camera_vcount == 719)),
    .chunk_tvalid(camera_axis_tvalid),
    .chunk_tready(camera_axis_tready),
    .chunk_tdata(camera_axis_tdata),
    .chunk_tlast(camera_axis_tlast));
  
  logic [127:0] camera_ui_axis_tdata;
  logic         camera_ui_axis_tlast;
  logic         camera_ui_axis_tready;
  logic         camera_ui_axis_tvalid;
  logic         camera_ui_axis_prog_empty;

  // FIFO data queue of 128-bit messages, crosses clock domains to the 81.25MHz
  // UI clock of the memory interface
  ddr_fifo_wrap camera_data_fifo(
    .sender_rst(sys_rst_camera),
    .sender_clk(clk_camera),
    .sender_axis_tvalid(camera_axis_tvalid),
    .sender_axis_tready(camera_axis_tready),
    .sender_axis_tdata(camera_axis_tdata),
    .sender_axis_tlast(camera_axis_tlast),
    .receiver_clk(clk_ui),
    .receiver_axis_tvalid(camera_ui_axis_tvalid),
    .receiver_axis_tready(camera_ui_axis_tready),
    .receiver_axis_tdata(camera_ui_axis_tdata),
    .receiver_axis_tlast(camera_ui_axis_tlast),
    .receiver_axis_prog_empty(camera_ui_axis_prog_empty));

  logic [127:0] display_ui_axis_tdata;
  logic         display_ui_axis_tlast;
  logic         display_ui_axis_tready;
  logic         display_ui_axis_tvalid;
  logic         display_ui_axis_prog_full;

  // these are the signals that the MIG IP needs for us to define!
  // MIG UI --> generic outputs
  logic [26:0]  app_addr;
  logic [2:0]   app_cmd;
  logic         app_en;
  // MIG UI --> write outputs
  logic [127:0] app_wdf_data;
  logic         app_wdf_end;
  logic         app_wdf_wren;
  logic [15:0]  app_wdf_mask;
  // MIG UI --> read inputs
  logic [127:0] app_rd_data;
  logic         app_rd_data_end;
  logic         app_rd_data_valid;
  // MIG UI --> generic inputs
  logic         app_rdy;
  logic         app_wdf_rdy;
  // MIG UI --> misc
  logic         app_sr_req; 
  logic         app_ref_req;
  logic         app_zq_req; 
  logic         app_sr_active;
  logic         app_ref_ack;
  logic         app_zq_ack;
  logic         init_calib_complete;
  

  // this traffic generator handles reads and writes issued to the MIG IP,
  // which in turn handles the bus to the DDR chip.
  traffic_generator readwrite_looper(
    // Outputs
    .app_addr         (app_addr[26:0]),
    .app_cmd          (app_cmd[2:0]),
    .app_en           (app_en),
    .app_wdf_data     (app_wdf_data[127:0]),
    .app_wdf_end      (app_wdf_end),
    .app_wdf_wren     (app_wdf_wren),
    .app_wdf_mask     (app_wdf_mask[15:0]),
    .app_sr_req       (app_sr_req),
    .app_ref_req      (app_ref_req),
    .app_zq_req       (app_zq_req),
    .write_axis_ready (camera_ui_axis_tready),
    .read_axis_data   (display_ui_axis_tdata),
    .read_axis_tlast  (display_ui_axis_tlast),
    .read_axis_valid  (display_ui_axis_tvalid),
    // Inputs
    .clk_in           (clk_ui),
    .rst_in           (sys_rst_ui),
    .app_rd_data      (app_rd_data[127:0]),
    .app_rd_data_end  (app_rd_data_end),
    .app_rd_data_valid(app_rd_data_valid),
    .app_rdy          (app_rdy),
    .app_wdf_rdy      (app_wdf_rdy),
    .app_sr_active    (app_sr_active),
    .app_ref_ack      (app_ref_ack),
    .app_zq_ack       (app_zq_ack),
    .init_calib_complete(init_calib_complete),
    .write_axis_data  (camera_ui_axis_tdata),
    .write_axis_tlast (camera_ui_axis_tlast),
    .write_axis_valid (camera_ui_axis_tvalid),
    .write_axis_smallpile(camera_ui_axis_prog_empty),
    .read_axis_af     (display_ui_axis_prog_full),
    .read_axis_ready  (display_ui_axis_tready)
  );

  // the MIG IP!
  ddr3_mig ddr3_mig_inst 
    (
    .ddr3_dq(ddr3_dq),
    .ddr3_dqs_n(ddr3_dqs_n),
    .ddr3_dqs_p(ddr3_dqs_p),
    .ddr3_addr(ddr3_addr),
    .ddr3_ba(ddr3_ba),
    .ddr3_ras_n(ddr3_ras_n),
    .ddr3_cas_n(ddr3_cas_n),
    .ddr3_we_n(ddr3_we_n),
    .ddr3_reset_n(ddr3_reset_n),
    .ddr3_ck_p(ddr3_ck_p),
    .ddr3_ck_n(ddr3_ck_n),
    .ddr3_cke(ddr3_cke),
    .ddr3_dm(ddr3_dm),
    .ddr3_odt(ddr3_odt),
    .sys_clk_i(clk_migref),
    .app_addr(app_addr),
    .app_cmd(app_cmd),
    .app_en(app_en),
    .app_wdf_data(app_wdf_data),
    .app_wdf_end(app_wdf_end),
    .app_wdf_wren(app_wdf_wren),
    .app_rd_data(app_rd_data),
    .app_rd_data_end(app_rd_data_end),
    .app_rd_data_valid(app_rd_data_valid),
    .app_rdy(app_rdy),
    .app_wdf_rdy(app_wdf_rdy), 
    .app_sr_req(app_sr_req),
    .app_ref_req(app_ref_req),
    .app_zq_req(app_zq_req),
    .app_sr_active(app_sr_active),
    .app_ref_ack(app_ref_ack),
    .app_zq_ack(app_zq_ack),
    .ui_clk(clk_ui), 
    .ui_clk_sync_rst(sys_rst_ui),
    .app_wdf_mask(app_wdf_mask),
    .init_calib_complete(init_calib_complete),
    // .device_temp(device_temp),
    .sys_rst(!sys_rst_migref) // active low
  );
  
  logic [127:0] display_axis_tdata;
  logic         display_axis_tlast;
  logic         display_axis_tready;
  logic         display_axis_tvalid;
  logic         display_axis_prog_empty;
  
  ddr_fifo_wrap pdfifo(
    .sender_rst(sys_rst_ui),
    .sender_clk(clk_ui),
    .sender_axis_tvalid(display_ui_axis_tvalid),
    .sender_axis_tready(display_ui_axis_tready),
    .sender_axis_tdata(display_ui_axis_tdata),
    .sender_axis_tlast(display_ui_axis_tlast),
    .sender_axis_prog_full(display_ui_axis_prog_full),
    .receiver_clk(clk_pixel),
    .receiver_axis_tvalid(display_axis_tvalid),
    .receiver_axis_tready(display_axis_tready),
    .receiver_axis_tdata(display_axis_tdata),
    .receiver_axis_tlast(display_axis_tlast),
    .receiver_axis_prog_empty(display_axis_prog_empty));

  logic frame_buff_tvalid;
  logic frame_buff_tready;
  logic [15:0] frame_buff_tdata;
  logic        frame_buff_tlast;

  unstacker unstacker_inst(
    .clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .chunk_tvalid(display_axis_tvalid),
    .chunk_tready(display_axis_tready),
    .chunk_tdata(display_axis_tdata),
    .chunk_tlast(display_axis_tlast),
    .pixel_tvalid(frame_buff_tvalid),
    .pixel_tready(frame_buff_tready),
    .pixel_tdata(frame_buff_tdata),
    .pixel_tlast(frame_buff_tlast));

  // might be off initially, but the tlast + tready check here gets everything back in sync
  always_comb begin
    if (frame_buff_tlast) begin
      frame_buff_tready = (hcount_hdmi == 1279) && (vcount_hdmi == 719);
    end else begin
      frame_buff_tready = active_draw_hdmi; 
    end
  end
  
  assign frame_buff_dram = frame_buff_tvalid ? frame_buff_tdata : 16'h2277;

  logic good_addr = (hcount_hdmi<1280)&&(vcount_hdmi<720);

  // split frame_buff into 3 8 bit color channels (5:6:5 adjusted accordingly)
  // remapped frame_buffer outputs with 8 bits for r, g, b
  logic [7:0] fb_red, fb_green, fb_blue;
  always_ff @(posedge clk_pixel)begin
    fb_red <= good_addr?{frame_buff_raw[15:11],3'b0}:8'b0;
    fb_green <= good_addr?{frame_buff_raw[10:5], 2'b0}:8'b0;
    fb_blue <= good_addr?{frame_buff_raw[4:0],3'b0}:8'b0;
  end

  // Pixel Processing pre-HDMI output
  // RGB to YCrCb
  // output of rgb to ycrcb conversion (10 bits due to module):
  logic [9:0] y_full, cr_full, cb_full; //ycrcb conversion of full pixel
  // bottom 8 of y, cr, cb conversions:
  logic [7:0] y, cr, cb; //ycrcb conversion of full pixel
  // Convert RGB of full pixel to YCrCb
  // See lecture 07 for YCrCb discussion.
  // Module has a 3 cycle latency - TODO pipeline
  rgb_to_ycrcb rgbtoycrcb_m(
    .clk_in(clk_pixel),
    .r_in(fb_red),
    .g_in(fb_green),
    .b_in(fb_blue),
    .y_out(y_full),
    .cr_out(cr_full),
    .cb_out(cb_full)
  );

  logic configure_piece;
  logic set_parameters;

  // channel select module (select which of six color channels to mask):
  logic [2:0] channel_sel [1:0];
  logic [7:0] selected_channel [1:0];
  // selected_channel could contain any of the six color channels depend on selection

  // threshold module (apply masking threshold):
  // threshold values used to determine what value  passes:
  logic [7:0] lower_threshold [1:0];
  logic [7:0] upper_threshold [1:0];
  logic       mask [1:0]; //Whether or not thresholded pixel is 1 or 0

  // take lower 8 of full outputs.
  // treat cr and cb as signed numbers, invert the MSB to get an unsigned equivalent ( [-128,128) maps to [0,256) )
  assign y = y_full[7:0];
  assign cr = {!cr_full[7],cr_full[6:0]};
  assign cb = {!cb_full[7],cb_full[6:0]};

  // so we can configure for two pieces
  always_ff @(posedge clk_pixel) begin
    if (sys_rst_pixel) begin
      configure_piece <= 0;
      set_parameters <= 0;
      channel_sel[0] <= 0;
      channel_sel[1] <= 0;
      lower_threshold[0] <= 0;
      lower_threshold[1] <= 0;
      upper_threshold[0] <= 0;
      upper_threshold[1] <= 0;
    end else begin
      configure_piece <= btn[1];
      set_parameters <= btn[2];
      if (set_parameters) begin
        if (configure_piece) begin
          channel_sel[1] <= sw[3:1];
          lower_threshold[1] <= {sw[11:8],4'b0};
          upper_threshold[1] <= {sw[15:12],4'b0};
        end else begin
          channel_sel[0] <= sw[3:1];
          lower_threshold[0] <= {sw[11:8],4'b0};
          upper_threshold[0] <= {sw[15:12],4'b0};
        end
      end
    end
  end

  generate
    // we need two channel select and threshold modules
    for (genvar i = 0; i < 2; i = i + 1) begin
      // * 3'b000: green
      // * 3'b001: red
      // * 3'b010: blue
      // * 3'b011: not valid
      // * 3'b100: y (luminance)
      // * 3'b101: Cr (Chroma Red)
      // * 3'b110: Cb (Chroma Blue)
      // * 3'b111: not valid
      // Channel Select: Takes in the full RGB and YCrCb information and
      // chooses one of them to output as an 8 bit value
      channel_select mcs(
        .sel_in(channel_sel[i]),
        .r_in(fb_red),    
        .g_in(fb_green),  
        .b_in(fb_blue),   
        .y_in(y),
        .cr_in(cr),
        .cb_in(cb),
        .channel_out(selected_channel[i])
      );

      // Thresholder: Takes in the full selected channedl and
      // based on upper and lower bounds provides a binary mask bit
      // * 1 if selected channel is within the bounds (inclusive)
      // * 0 if selected channel is not within the bounds
      threshold mt(
        .clk_in(clk_pixel),
        .rst_in(sys_rst_pixel),
        .pixel_in(selected_channel[i]),
        .lower_bound_in(lower_threshold[i]),
        .upper_bound_in(upper_threshold[i]),
        .mask_out(mask[i]) //single bit if pixel within mask.
      );
    end
  endgenerate


  logic [6:0] ss_c;
  // modified version of seven segment display for showing
  // thresholds and selected channel
  // special customized version
  ssc mssc(.clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .lt_in((configure_piece)?lower_threshold[1]:lower_threshold[0]),
    .ut_in((configure_piece)?upper_threshold[1]:upper_threshold[0]),
    .channel_sel_in((configure_piece)?channel_sel[1]:channel_sel[0]),
    .cat_out(ss_c),
    .an_out({ss0_an, ss1_an})
  );
  assign ss0_c = ss_c; // control upper four digit's cathodes!
  assign ss1_c = ss_c; // same as above but for lower four digits!

  // HDMI video signal generator
  video_sig_gen vsg
    (
    .pixel_clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .hcount_out(hcount_hdmi),
    .vcount_out(vcount_hdmi),
    .vs_out(vsync_hdmi),
    .hs_out(hsync_hdmi),
    .nf_out(nf_hdmi),
    .ad_out(active_draw_hdmi),
    .fc_out(frame_count_hdmi)
  );

  parameter N = 8;
  localparam N2 = N*N;

  logic [10:0] x_pcom, x_pcom_calc;
  logic [9:0] y_pcom, y_pcom_calc; 

  logic [10:0] x_min_calc, x_max_calc;
  logic [9:0] y_min_calc, y_max_calc;

  logic [10:0] x_space_calc, x_space;
  logic [9:0] y_space_calc, y_space;

  logic [10:0] x_min, x_max;
  logic [9:0] y_min, y_max;
  logic [$clog2(N)-1:0] x_coord_calc, y_coord_calc, x_coord, y_coord;

  logic valid_piece_r, valid_corner_r, valid_piece, valid_corner;

  recognition rec(
    .clk_in(clk_pixel),
    .rst_in(sys_rst_recognition),
    .hcount_in(hcount_hdmi),
    .vcount_in(vcount_hdmi),
    .new_frame_in(nf_hdmi),
    .valid_corner_in(mask[0]),
    .valid_piece_in(mask[1]),

    .x_min_out(x_min_calc),
    .x_max_out(x_max_calc),
    .y_min_out(y_min_calc),
    .y_max_out(y_max_calc),
    .x_space_out(x_space_calc),
    .y_space_out(y_space_calc),
    .x_out(x_coord_calc),
    .y_out(y_coord_calc),
    .coord_x_out(x_pcom_calc),
    .coord_y_out(y_pcom_calc),
    .valid_piece_out(valid_piece_r),
    .valid_corner_out(valid_corner_r)
  );

  overlay_stabilizer stabilizer
  (
    .clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .board_x_left_in(x_min_calc),
    .board_x_right_in(x_max_calc),
    .board_y_top_in(y_min_calc),
    .board_y_bottom_in(y_max_calc),
    .x_space_in(x_space_calc),
    .y_space_in(y_space_calc),
    .x_pcom_in(x_pcom_calc),
    .y_pcom_in(y_pcom_calc),
    .x_coord_in(x_coord_calc),
    .y_coord_in(y_coord_calc),
    .valid_corner_in(valid_corner_r),
    .valid_piece_in(valid_piece_r),

    .board_x_left_out(x_min),
    .board_x_right_out(x_max),
    .board_y_top_out(y_min),
    .board_y_bottom_out(y_max),
    .x_space_out(x_space),
    .y_space_out(y_space),
    .x_pcom_out(x_pcom),
    .y_pcom_out(y_pcom),
    .x_coord_out(x_coord),
    .y_coord_out(y_coord),
    .valid_corner_out(valid_corner),
    .valid_piece_out(valid_piece)
  );

  // solver and game state stuff
  logic [0:2*N*N-1] board;
  logic [0:2*N*N-1] board_hdmi;

  localparam WHITE = 1;
  localparam BLACK = 0;

  logic start_solver;
  logic [$clog2(N)-1:0] black_row, black_col;
  logic black_valid;
  logic [$clog2(N)-1:0] white_row, white_col;
  logic white_valid;
  logic [$clog2(N*N):0] white_score, black_score;

  logic [$clog2(N)-1:0] black_row_hdmi, black_col_hdmi;
  logic black_valid_hdmi;
  logic valid_player_move, solver_working, valid_player_move_hdmi, solver_working_hdmi;
  logic [$clog2(N*N):0] white_score_hdmi, black_score_hdmi;

  // clock domain crossing
  solver_to_hdmi_fifo solver_to_hdmi_sync
  (
    .rst(sys_game),
    .wr_clk(clk_solver),
    .rd_clk(clk_pixel),
    .din({board, valid_player_move, solver_working, white_score, black_score}),
    // read clock is faster, so fifo should never overflow even if always writing and reading
    .wr_en(1),
    .rd_en(1),
    .dout({board_hdmi, valid_player_move_hdmi, solver_working_hdmi, white_score_hdmi, black_score_hdmi})
  );


  assign black_row_hdmi = y_coord;
  assign black_col_hdmi = x_coord;
  assign black_valid_hdmi = valid_piece;

  hdmi_to_solver_fifo hdmi_to_solver_sync
  (
    .rst(sys_rst_pixel),
    .wr_clk(clk_pixel),
    .rd_clk(clk_solver),
    .din({black_row_hdmi, black_col_hdmi, black_valid_hdmi}),
    .wr_en(black_valid_hdmi || nf_hdmi),
    .rd_en(1),
    .dout({black_row, black_col, black_valid})
  );

  assign led[0] = solver_working;
  assign led[1] = valid_player_move;
  // assign led[7:2] = white_score;
  // assign led[13:8] = black_score;
  assign led[4:2] = black_row;
  assign led[7:5] = black_col;
  assign led[8] = black_valid;

  logic game_over;

  state_controller manager
  (
    .clk_in(clk_solver),
    .rst_in(sys_game),
    .black_move_row_in(black_row),
    .black_move_col_in(black_col),
    .black_move_in(black_valid),
    .white_move_row_in(white_row),
    .white_move_col_in(white_col),
    .white_move_in(white_valid),
    .player_confirm_move_in(make_move),
    .board_out(board),
    .valid_player_move_out(valid_player_move),
    .solver_busy_out(solver_working),
    .solver_start_out(start_solver),
    .score_white_out(white_score),
    .score_black_out(black_score),
    .game_over_out(game_over), 
    .error_out()
  );


  localparam max_search_depth = 15;

  logic [$clog2(N*N)-1:0] moves_left;
  logic [$clog2(max_search_depth)-1:0] solver_depth;
  assign moves_left = N2 - white_score - black_score;

  depth_picker depth_picker_inst(
    .moves_left(moves_left),
    .depth_out(solver_depth)
  );

  solver game_engine
  (
    .clk_in(clk_solver),
    .rst_in(sys_game),
    .data_valid_in(start_solver),
    .board_in(board),
    .max_player_in(WHITE),
    .search_depth_in(solver_depth),
    .move_out_row(white_row),
    .move_out_col(white_col),
    .eval_out(),
    .data_valid_out(white_valid)
  );

  // Video Mux: select from the different display modes based on switch values
  // used with switches for display selections
  logic [1:0] display_choice;
  logic [1:0] target_choice;

  assign display_choice = sw[5:4];
  assign target_choice =  sw[7:6];

  // choose what to display from the camera:
  // * 'b00:  normal camera out
  // * 'b01:  selected channel image in grayscale
  // * 'b10:  masked pixel (all on if 1, all off if 0)
  // * 'b11:  chroma channel with mask overtop as magenta
  //

  // * 'b00: projection
  // * 'b01: crosshair
  // * 'b10: nothing
  // * 'b11: nothing

  // testing crosshairs
  logic [7:0] ch_red, ch_green, ch_blue;

  //Create Crosshair patter on center of mass:
  //0 cycle latency
  always_comb begin
    ch_red   = ((vcount_hdmi==y_pcom) || (hcount_hdmi==x_pcom) 
      || (vcount_hdmi <= y_max && vcount_hdmi >= y_min && (hcount_hdmi == x_max || hcount_hdmi == x_min))
      || (hcount_hdmi <= x_max && hcount_hdmi >= x_min && (vcount_hdmi == y_max || vcount_hdmi == y_min))
      )?8'hFF:8'h00;
    ch_green = ((vcount_hdmi==y_pcom) || (hcount_hdmi==x_pcom)
      || (vcount_hdmi <= y_max && vcount_hdmi >= y_min && (hcount_hdmi == x_max || hcount_hdmi == x_min))
      || (hcount_hdmi <= x_max && hcount_hdmi >= x_min && (vcount_hdmi == y_max || vcount_hdmi == y_min))
      )?8'hFF:8'h00;
    ch_blue  = ((vcount_hdmi==y_pcom) || (hcount_hdmi==x_pcom)
      || (vcount_hdmi <= y_max && vcount_hdmi >= y_min && (hcount_hdmi == x_max || hcount_hdmi == x_min))
      || (hcount_hdmi <= x_max && hcount_hdmi >= x_min && (vcount_hdmi == y_max || vcount_hdmi == y_min))
      )?8'hFF:8'h00;
  end

  // Registers for overlay
  logic [23:0] overlay_out_data, final_video_data;

  // 3 cycle latency
  overlay overlay_inst(
    .clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .video_in({fb_red, fb_green, fb_blue}),
    .hcount_in(hcount_hdmi),
    .vcount_in(vcount_hdmi),
    .valid_in(active_draw_hdmi),
    .tabulate_in(nf_hdmi),

    .board_in(board_hdmi),

    .board_x_left_in(x_min),
    .board_x_right_in(x_max),
    .board_y_top_in(y_min),
    .board_y_bottom_in(y_max),
    .x_space_in(x_space),
    .y_space_in(y_space),
    .board_boundary_valid_in(valid_corner),

    .potential_piece_row_in(y_coord),
    .potential_piece_col_in(x_coord),
    .potential_piece_x_in(x_pcom),
    .potential_piece_y_in (y_pcom),
    .potential_piece_valid_in(valid_piece),

    .move_valid_in(valid_player_move_hdmi),
    .solver_working_in(solver_working_hdmi),
    .game_over_in(game_over),
    .video_out(overlay_out_data)
  );

  // 2 cycle latency from BRAM
  sprite_module sprites
  (
    .clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .hcount_in(hcount_hdmi),
    .vcount_in(vcount_hdmi),
    .valid_in(active_draw_hdmi),
    .tabulate_in(nf_hdmi),
    .video_in(overlay_out_data),
    .white_score_in(white_score_hdmi),
    .black_score_in(black_score_hdmi),
    .game_over_in(game_over),
    .video_out(final_video_data)
  );

  // Registers for video_mux
  logic [23:0] video_mux_out_data;
  logic        video_mux_out_valid;
  logic        video_mux_out_hsync;
  logic        video_mux_out_vsync;

  video_mux mvm(
    .bg_in(display_choice), //choose background
    .target_in(target_choice), //choose target
    .camera_pixel_in(final_video_data), 
    .camera_y_in(y), //luminance 
    .channel_in((configure_piece)?selected_channel[1]:selected_channel[0]), //current channel being drawn 
    .thresholded_pixel_in((configure_piece)?mask[1]:mask[0]), //one bit mask signal
    .coms({ch_red, ch_green, ch_blue}), 
    .pixel_out(video_mux_out_data) //output to overlay
  );

  // Assign overlay output to HDMI output
  assign {red, green, blue} = video_mux_out_data;

  // HDMI Output: just like before!

  logic [9:0] tmds_10b [0:2]; //output of each TMDS encoder!
  logic       tmds_signal [2:0]; //output of each TMDS serializer!

  // three tmds_encoders (blue, green, red)
  // note green should have no control signal like red
  // the blue channel DOES carry the two sync signals:
  //  * control_in[0] = horizontal sync signal
  //  * control_in[1] = vertical sync signal

  tmds_encoder tmds_red(
    .clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .data_in(red),
    .control_in(2'b0),
    .ve_in(active_draw_hdmi),
    .tmds_out(tmds_10b[2]));

  tmds_encoder tmds_green(
    .clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .data_in(green),
    .control_in(2'b0),
    .ve_in(active_draw_hdmi),
    .tmds_out(tmds_10b[1]));

  tmds_encoder tmds_blue(
    .clk_in(clk_pixel),
    .rst_in(sys_rst_pixel),
    .data_in(blue),
    .control_in({vsync_hdmi,hsync_hdmi}),
    .ve_in(active_draw_hdmi),
    .tmds_out(tmds_10b[0]));


  //three tmds_serializers (blue, green, red):
  tmds_serializer red_ser(
    .clk_pixel_in(clk_pixel),
    .clk_5x_in(clk_5x),
    .rst_in(sys_rst_pixel),
    .tmds_in(tmds_10b[2]),
    .tmds_out(tmds_signal[2]));
  tmds_serializer green_ser(
    .clk_pixel_in(clk_pixel),
    .clk_5x_in(clk_5x),
    .rst_in(sys_rst_pixel),
    .tmds_in(tmds_10b[1]),
    .tmds_out(tmds_signal[1]));
  tmds_serializer blue_ser(
    .clk_pixel_in(clk_pixel),
    .clk_5x_in(clk_5x),
    .rst_in(sys_rst_pixel),
    .tmds_in(tmds_10b[0]),
    .tmds_out(tmds_signal[0]));

  // output buffers generating differential signals:
  // three for the r,g,b signals and one that is at the pixel clock rate
  // the HDMI receivers use recover logic coupled with the control signals asserted
  // during blanking and sync periods to synchronize their faster bit clocks off
  // of the slower pixel clock (so they can recover a clock of about 742.5 MHz from
  // the slower 74.25 MHz clock)
  OBUFDS OBUFDS_blue (.I(tmds_signal[0]), .O(hdmi_tx_p[0]), .OB(hdmi_tx_n[0]));
  OBUFDS OBUFDS_green(.I(tmds_signal[1]), .O(hdmi_tx_p[1]), .OB(hdmi_tx_n[1]));
  OBUFDS OBUFDS_red  (.I(tmds_signal[2]), .O(hdmi_tx_p[2]), .OB(hdmi_tx_n[2]));
  OBUFDS OBUFDS_clock(.I(clk_pixel), .O(hdmi_clk_p), .OB(hdmi_clk_n));

  // register writes to the camera

  // The OV5640 has an I2C bus connected to the board, which is used
  // for setting all the hardware settings (gain, white balance,
  // compression, image quality, etc) needed to start the camera up.
  // We've taken care of setting these all these values for you:
  // "rom.mem" holds a sequence of bytes to be sent over I2C to get
  // the camera up and running, and we've written a design that sends
  // them just after a reset completes.

  // If the camera is not giving data, press your reset button.

  logic  busy, bus_active;
  logic  cr_init_valid, cr_init_ready;

  logic  recent_reset;
  always_ff @(posedge clk_camera) begin
    if (sys_rst_camera) begin
      recent_reset <= 1'b1;
      cr_init_valid <= 1'b0;
    end
    else if (recent_reset) begin
      cr_init_valid <= 1'b1;
      recent_reset <= 1'b0;
    end else if (cr_init_valid && cr_init_ready) begin
      cr_init_valid <= 1'b0;
    end
  end

  logic [23:0] bram_dout;
  logic [8:0]  bram_addr;

  // ROM holding pre-built camera settings to send
  xilinx_single_port_ram_read_first
    #(
    .RAM_WIDTH(24),
    .RAM_DEPTH(512),
    .RAM_PERFORMANCE("HIGH_PERFORMANCE"),
    .INIT_FILE("rom.mem")
  ) registers
      (
    .addra(bram_addr),     // Address bus, width determined from RAM_DEPTH
    .dina(24'b0),          // RAM input data, width determined from RAM_WIDTH
    .clka(clk_camera),     // Clock
    .wea(1'b0),            // Write enable
    .ena(1'b1),            // RAM Enable, for additional power savings, disable port when not in use
    .rsta(sys_rst_camera), // Output reset (does not affect memory contents)
    .regcea(1'b1),         // Output register enable
    .douta(bram_dout)      // RAM output data, width determined from RAM_WIDTH
  );

  logic [23:0] registers_dout;
  logic [8:0]  registers_addr;
  assign registers_dout = bram_dout;
  assign bram_addr = registers_addr;

  logic       con_scl_i, con_scl_o, con_scl_t;
  logic       con_sda_i, con_sda_o, con_sda_t;

  // NOTE these also have pullup specified in the xdc file!
  // access our inouts properly as tri-state pins
  IOBUF IOBUF_scl (.I(con_scl_o), .IO(i2c_scl), .O(con_scl_i), .T(con_scl_t) );
  IOBUF IOBUF_sda (.I(con_sda_o), .IO(i2c_sda), .O(con_sda_i), .T(con_sda_t) );

  // provided module to send data BRAM -> I2C
  camera_registers #(.RAM_DEPTH(512)) crw
    (.clk_in(clk_camera),
    .rst_in(sys_rst_camera),
    .init_valid(cr_init_valid),
    .init_ready(cr_init_ready),
    .scl_i(con_scl_i),
    .scl_o(con_scl_o),
    .scl_t(con_scl_t),
    .sda_i(con_sda_i),
    .sda_o(con_sda_o),
    .sda_t(con_sda_t),
    .bram_dout(registers_dout),
    .bram_addr(registers_addr));

  // a handful of debug signals for writing to registers
  // assign led[15:0] = 0;

endmodule // top_level


`default_nettype wire

`timescale 1ns / 1ps
`default_nettype none

module top_level_solver_test
  (
  input wire          clk_100mhz,
  // display leds
  output logic [15:0] led,
  input wire [15:0]   sw,
  input wire [3:0]    btn,
  output logic [2:0]  rgb0,
  output logic [2:0]  rgb1
);

  // make rgb off
  assign rgb0 = 0;
  assign rgb1 = 0;

  // control map
  // btn[0] - system reset
  // btn[1] - toggle second profile (first profile for kmeans, second profile for game piece)
  //        - seven segment display also affected by this state
  // btn[2] - set value for thresholds and channels
  // sw[0] - camera off
  // sw[3:1] - camera mask - r,g,b,black,y,cr,cb,black
  // sw[5:4] - image display - raw, color channel, masked, pink mask over greyscale chroma
  // sw[7:6] - nothing, k means com + com, projection, magenta mask for testing
  // sw[11:8] - lower bound
  // sw[15:12] - upper bound

  logic          sys_game;

  logic          clk_pixel;

  logic clk_solver;

  // clocking wizards to generate the clock speeds we need for our different domains
  // clk_camera: 200MHz, fast enough to comfortably sample the cameera's PCLK (50MHz)
  cw_solver_clk_wiz wizard_solver(
    .clk_in1(clk_100mhz),
    .clk_solver(clk_solver),
    .reset(0)
  );

  assign sys_game = btn[0];

  localparam N = 8;

  // solver and game state stuff
  (* dont_touch = "yes" *) logic [0:2*N*N-1] board;

  // logic [$clog2(N)-1:0] i;
  // logic [$clog2(N)-1:0] j;
  // logic [31:0] data;

  // crc32 random
  // (
  //   .clk_in(clk_pixel),
  //   .rst_in(sys_game),
  //   .data_valid_in(1),
  //   .data_in(sw[0]),
  //   .data_out(data)
  // );

  // always_ff @(posedge clk_pixel) begin
  //   if(sys_game) begin
  //     i <= 0;
  //     j <= 0;
  //   end else begin
  //     if (i == 7) begin
  //       i <= 0;
  //     end else begin
  //       i <= i + 1;
  //     end
  //     if (j == 7) begin
  //       j <= 0;
  //     end else begin
  //       j <= j + 1;
  //     end
  //     board[2 * (i * N + j) +: 2] <= data[1:0];
  //   end
  // end

  // (* dont_touch = "yes" *) logic [0:N*N-1] move;

  // legal_moves moves
  // (
  //   .clk_in(clk_pixel),
  //   .rst_in(sys_game),
  //   .board_in(board),
  //   .max_player_in(sw[1]),
  //   .legal_moves_out(move),
  //   .num_legal_moves_out(led)
  // );
  game_state state
  (
    .clk_in(clk_solver),
    .rst_in(sys_game),
    .data_valid_in(btn[3]),
    .move_row_in(sw[2:0]),
    .move_col_in(sw[4:2]),
    .board_out(board),
    .next_player_out(led[0]),
    .error_out(led[1])
  );

  solver plswork
  (
    .clk_in(clk_solver),
    .rst_in(sys_game),
    .data_valid_in(btn[3]),
    .board_in(board),
    .max_player_in(0),
    .search_depth_in(3),
    .move_out_row(led[4:2]),
    .move_out_col(led[7:5]),
    .eval_out(led[15:8]),
    .data_valid_out()
  );



  // a handful of debug signals for writing to registers
  // assign led[15:0] = 0;

endmodule // top_level


`default_nettype wire


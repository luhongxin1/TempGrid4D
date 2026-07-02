clc; clear;

%% ========== 1. 用户核心输入区 ==========

% ---------- 网格拓扑 ----------
N = 2;   % X 方向单胞数
M = 4;   % Y 方向单胞数

temps.X_TOP = [
    250, 250;   % j=0  锚固端，无对比 (~平直)
    245, 245;   % j=1  弱上弯
    240, 240;   % j=2  中等上弯
    235, 235;   % j=3  强上弯
    230, 230;   % j=4  最强上弯（远端急剧卷起）
];
temps.X_BOT = [
    250, 250;
    250, 250;
    250, 250;
    255, 255;
    260, 260;
];
temps.Y_TOP = repmat(245, 4, 3);   % Y 梁中性，仅作连接
temps.Y_BOT = repmat(245, 4, 3);

% ---------- 节点温度（统一，视为被动区）----------
node_temp = 260;   % 节点块为 passive, 默认低收缩温度

% ---------- 几何参数 (严格对齐标定脚本) ----------
L          = 15.0;     % 杆变形段长度 (mm)
W          = 1.6;      % 杆/节点截面宽度与高度 (mm)
h_layer    = 0.08;     % 层高 (mm)
layers_bot = 10;       % 底半高层数
layers_top = 10;       % 顶半高层数
total_layers = layers_bot + layers_top;     % 20
line_width = 0.4;      % 线宽 (mm)
num_paths  = round(W / line_width);          % 每杆并列线数 = 4

% ---------- 打印工艺参数 ----------
constant_speed = 30;             % 打印速度 (mm/s)
feedrate       = constant_speed * 60;   % mm/min
dwell_time_ms  = 1000;           % 温度切换驻留时间 (ms)

% ---------- 复制阵列 (2D 网格排布多个相同试件) ----------
num_rep_x           = 2;         % X 方向复制数量
num_rep_y           = 2;         % Y 方向复制数量
num_replicates      = num_rep_x * num_rep_y;   % 总试件数
replicate_spacing_x = 6;         % X 方向相邻试件间距 (mm)
replicate_spacing_y = 6;         % Y 方向相邻试件间距 (mm)

% ---------- 热床布局 ----------
bed_center_x = 128;
bed_center_y = 128;

% ---------- 输出文件名 ----------
tag          = sprintf('2_4frame1');
temp_file    = sprintf('temp_%s.path', tag);
output_gcode = sprintf('%s.gcode', tag);

%% ========== 2. 输入维度验证 ==========
assert(all(size(temps.X_TOP) == [M+1, N]), ...
    'temps.X_TOP 维度应为 [%d, %d], 实际为 [%d, %d]', ...
    M+1, N, size(temps.X_TOP,1), size(temps.X_TOP,2));
assert(all(size(temps.X_BOT) == [M+1, N]), ...
    'temps.X_BOT 维度应为 [%d, %d], 实际为 [%d, %d]', ...
    M+1, N, size(temps.X_BOT,1), size(temps.X_BOT,2));
assert(all(size(temps.Y_TOP) == [M, N+1]), ...
    'temps.Y_TOP 维度应为 [%d, %d], 实际为 [%d, %d]', ...
    M, N+1, size(temps.Y_TOP,1), size(temps.Y_TOP,2));
assert(all(size(temps.Y_BOT) == [M, N+1]), ...
    'temps.Y_BOT 维度应为 [%d, %d], 实际为 [%d, %d]', ...
    M, N+1, size(temps.Y_BOT,1), size(temps.Y_BOT,2));

% 温度范围合理性检查 (230 ~ 260 是标定区间)
all_temps = [temps.X_TOP(:); temps.X_BOT(:); temps.Y_TOP(:); temps.Y_BOT(:); node_temp];
if any(all_temps < 225) || any(all_temps > 265)
    warning('检测到温度值超出标定范围 [230, 260] °C, 请确认');
end

fprintf('=========================================================\n');
fprintf('  参数化 4D 网格生成器 -- %s\n', tag);
fprintf('=========================================================\n');
fprintf('[✓] 温度矩阵维度验证通过\n');
fprintf('    网格: %dx%d 单胞 | %d 条 X 杆 | %d 条 Y 杆 | %d 个节点 (单试件)\n', ...
    N, M, (M+1)*N, M*(N+1), (M+1)*(N+1));
fprintf('    复制: %d x %d = %d 个试件 (X方向间距 %.1f mm, Y方向间距 %.1f mm)\n', ...
    num_rep_x, num_rep_y, num_replicates, replicate_spacing_x, replicate_spacing_y);
fprintf('    几何: 杆长 %.1f mm, 截面 %.1fx%.1f mm, 共 %d 层\n', L, W, W, total_layers);
fprintf('    工艺: %.0f mm/s, 层高 %.2f mm, 延时 %d ms\n', constant_speed, h_layer, dwell_time_ms);

%% ========== 3. 几何布局计算 ==========
Total_X_single  = N * L + (N + 1) * W;         % 单试件 X 方向长度
Total_Y_single  = M * L + (M + 1) * W;         % 单试件 Y 方向长度
Total_X_all     = num_rep_x * Total_X_single + ...
                  (num_rep_x - 1) * replicate_spacing_x;   % 整体 X 跨度
Total_Y_all     = num_rep_y * Total_Y_single + ...
                  (num_rep_y - 1) * replicate_spacing_y;   % 整体 Y 跨度

offset_x_base = bed_center_x - Total_X_all / 2;      % 第一列试件的 x 起点
offset_y_base = bed_center_y - Total_Y_all / 2;      % 第一行试件的 y 起点

% 每个试件的 [offset_x, offset_y] 偏移量 (按行优先填入)
replicate_offsets = zeros(num_replicates, 2);
idx = 1;
for ry = 1:num_rep_y
    for rx = 1:num_rep_x
        replicate_offsets(idx, 1) = offset_x_base + ...
            (rx - 1) * (Total_X_single + replicate_spacing_x);
        replicate_offsets(idx, 2) = offset_y_base + ...
            (ry - 1) * (Total_Y_single + replicate_spacing_y);
        idx = idx + 1;
    end
end

fprintf('    布局: 总跨度 %.1f x %.1f mm, 位于热床中心 (%d, %d)\n', ...
    Total_X_all, Total_Y_all, bed_center_x, bed_center_y);

fid = fopen(temp_file, 'w');
if fid == -1, error('无法创建临时路径文件'); end

global_path_temps = [];   % 记录每条独立路径的目标温度

%% ========== 4. 逐层生成轨迹 ==========
for layer = 1:total_layers
    z_height  = layer * h_layer;
    is_bottom = (layer <= layers_bot);
    
    % ---- 阶段 A: 打印所有试件的所有节点 (统一 node_temp) ----
    % 先打所有试件节点, 只需一次 M109 切到 node_temp
    node_loops = floor(num_paths / 2);
    for r = 1:num_replicates
        offset_x_r = replicate_offsets(r, 1);
        offset_y_r = replicate_offsets(r, 2);
        for j = 1:(M+1)
            for i = 1:(N+1)
                ncx = offset_x_r + (i - 1) * (L + W) + W / 2;
                ncy = offset_y_r + (j - 1) * (L + W) + W / 2;
                write_node_square(fid, ncx, ncy, W, num_paths, line_width, ...
                                  z_height, feedrate, h_layer, layer);
                for lp = 1:node_loops
                    global_path_temps(end+1) = node_temp; %#ok<*SAGROW>
                end
            end
        end
    end
    
    % ---- 阶段 B: 收集所有试件的所有杆件, 全局按温度聚类排序 ----
    % rod_list: [type(2=X,3=Y), rep_idx, i_idx, j_idx, temp]
    rod_list = zeros(0, 5);
    
    for r = 1:num_replicates
        % X 向杆
        for j = 1:(M+1)
            for i = 1:N
                if is_bottom
                    t = temps.X_BOT(j, i);
                else
                    t = temps.X_TOP(j, i);
                end
                rod_list(end+1, :) = [2, r, i, j, t];
            end
        end
        % Y 向杆
        for j = 1:M
            for i = 1:(N+1)
                if is_bottom
                    t = temps.Y_BOT(j, i);
                else
                    t = temps.Y_TOP(j, i);
                end
                rod_list(end+1, :) = [3, r, i, j, t];
            end
        end
    end
    
    % 按温度排序: 奇数层降序, 偶数层升序 (相邻层末温 = 次层首温, 减少切换)
    % 次级排序键用 rep_idx, 保证同温度下试件按顺序打印 (减少空驶)
    if mod(layer, 2) == 1
        [~, si] = sortrows(rod_list, [-5, 2]);
    else
        [~, si] = sortrows(rod_list, [ 5, 2]);
    end
    rod_list = rod_list(si, :);
    
    % ---- 阶段 C: 写入杆件路径 ----
    for k = 1:size(rod_list, 1)
        type = rod_list(k, 1);
        r    = rod_list(k, 2);
        i    = rod_list(k, 3);
        j    = rod_list(k, 4);
        t    = rod_list(k, 5);
        offset_x_r = replicate_offsets(r, 1);
        offset_y_r = replicate_offsets(r, 2);
        
        if type == 2
            % X 向杆: 中心坐标
            cx = offset_x_r + W + (i - 1) * (L + W) + L / 2;
            cy = offset_y_r + (j - 1) * (L + W) + W / 2;
            write_zigzag_x(fid, cx, cy, L, num_paths, line_width, ...
                           z_height, feedrate, h_layer, layer);
        else
            % Y 向杆: 中心坐标
            cx = offset_x_r + (i - 1) * (L + W) + W / 2;
            cy = offset_y_r + W + (j - 1) * (L + W) + L / 2;
            write_zigzag_y(fid, cx, cy, L, num_paths, line_width, ...
                           z_height, feedrate, h_layer, layer);
        end
        global_path_temps(end+1) = t;
    end
end

fclose(fid);
fprintf('[✓] 轨迹文件生成: 共 %d 条独立挤出路径\n', length(global_path_temps));

%% ========== 5. 转换为基础 G-code ==========
if exist('trajectories_to_gcode.m', 'file') == 0
    error('未找到 trajectories_to_gcode.m, 请确认其与本脚本同目录');
end
fprintf('[·] 正在生成基础 G-code ...\n');
trajectories_to_gcode(temp_file, output_gcode);
if exist(temp_file, 'file'), delete(temp_file); end

%% ========== 6. 后处理 -- 注入 M109 温控指令 ==========
fprintf('[·] 扫描 G-code, 注入 M109 防漏料温控 ...\n');
lines = splitlines(fileread(output_gcode));

% --- 6a. 解析每条独立挤出路径块的起始行号 ---
traj_start_lines = [];
is_in_traj = false;
for i = 1:length(lines)
    line = strtrim(lines{i});
    is_extrusion = startsWith(line, 'G1 ') && contains(line, 'X') && ...
                   contains(line, 'Y') && contains(line, 'E');
    if is_extrusion
        if ~is_in_traj
            traj_start_lines(end+1) = i;
            is_in_traj = true;
        end
    else
        if startsWith(line, 'G0 ') || startsWith(line, ';travel') || ...
           startsWith(line, ';retract')
            is_in_traj = false;
        end
    end
end

% 路径数与记录温度数必须一一对应
if length(traj_start_lines) ~= length(global_path_temps)
    error('映射失败! 路径温度记录(%d) ≠ G-code 路径块数(%d)', ...
        length(global_path_temps), length(traj_start_lines));
end

% --- 6b. 找出所有温度变化点, 定位最佳 M109 注射位置 (;prime 之前) ---
injections = containers.Map('KeyType', 'int32', 'ValueType', 'int32');
current_temp = -1;

for k = 1:length(global_path_temps)
    tgt = global_path_temps(k);
    if tgt ~= current_temp
        L_start    = traj_start_lines(k);
        inject_idx = L_start;
        
        % 往回找 ;prime (负压状态, 最安全的温度切换时机)
        for Lb = (L_start-1):-1:1
            if startsWith(lines{Lb}, 'G1 ') && contains(lines{Lb}, 'X') && ...
               contains(lines{Lb}, 'E')
                break;   % 撞到上一条挤出, 停止
            end
            if contains(lines{Lb}, ';prime')
                inject_idx = Lb;
                break;
            end
        end
        
        % 兜底: 若未找到 ;prime, 改找 ;travel
        if inject_idx == L_start
            for Lb = (L_start-1):-1:1
                if startsWith(lines{Lb}, 'G1 ') && contains(lines{Lb}, 'X') && ...
                   contains(lines{Lb}, 'E')
                    break;
                end
                if contains(lines{Lb}, ';travel')
                    inject_idx = Lb;
                    break;
                end
            end
        end
        
        injections(int32(inject_idx)) = tgt;
        current_temp = tgt;
    end
end

% --- 6c. 写入注入后的 G-code ---
fid_out = fopen(output_gcode, 'w');
z_targets = (1:total_layers) * h_layer;
z_strings = arrayfun(@(z) sprintf('Z%.4f', z), z_targets, 'UniformOutput', false);
layer_processed = false(1, total_layers);

for i = 1:length(lines)
    line = lines{i};
    
    % 注入 M109 温控块
    if injections.isKey(int32(i))
        t_val = injections(int32(i));
        fprintf(fid_out, '\n; ==================================================\n');
        fprintf(fid_out, '; --- M109 Injection: Nozzle -> %d C ---\n', t_val);
        fprintf(fid_out, 'M109 S%d ; 动态切换并等待喷嘴达温\n', t_val);
        fprintf(fid_out, 'G4 P%d  ; 负压驻留 %d ms 热平衡, 防漏料\n', dwell_time_ms, dwell_time_ms);
        fprintf(fid_out, 'M106 S255 ; 冷却风扇 100%%\n');
        fprintf(fid_out, '; ==================================================\n');
    end
    
    % 层起始标记 + 风扇保持
    if startsWith(line, 'G1 ') || startsWith(line, 'G0 ')
        for l = 1:total_layers
            if ~layer_processed(l) && contains(line, z_strings{l})
                fprintf(fid_out, '; --- Layer %d Start ---\n', l);
                fprintf(fid_out, 'M106 S255\n');
                layer_processed(l) = true;
                break;
            end
        end
    end
    
    fprintf(fid_out, '%s\n', line);
end
fclose(fid_out);

fprintf('=========================================================\n');
fprintf('[✓] G-code 已保存: %s\n', output_gcode);
fprintf('    温度切换总次数: %d\n', injections.Count);
fprintf('    (理论每层最少切换次数 = 层内不同温度数 - 1)\n');
fprintf('=========================================================\n');


%% ========== 辅助函数 ==========

function write_node_square(fid, ncx, ncy, W, num_paths, line_width, z, feedrate, h_layer, layer)
% 节点方块: 螺旋式向内方环 (同原版逻辑)
    loops = floor(num_paths / 2);   % 4 条线 → 2 环
    for l = 1:loops
        r  = W/2 - (l - 0.5) * line_width;
        x1 = ncx - r;  x2 = ncx + r;
        y1 = ncy - r;  y2 = ncy + r;
        
        fprintf(fid, '5\n');
        if mod(layer, 2) == 1
            pts = [x1 y1; x2 y1; x2 y2; x1 y2; x1 y1];
        else
            pts = [x1 y1; x1 y2; x2 y2; x2 y1; x1 y1];
        end
        for k = 1:5
            fprintf(fid, '%.4f %.4f %.4f %.4f %.4f\n', ...
                pts(k,1), pts(k,2), z, feedrate, h_layer);
        end
    end
end

function write_zigzag_x(fid, cx, cy, L, num_paths, line_width, z, feedrate, h_layer, layer)
% X 方向杆: 沿 x 走 zig-zag, y 方向并列 num_paths 条线
    pts = zeros(num_paths * 2, 5);
    idx = 1;
    for p = 1:num_paths
        y_curr = cy + (p - (num_paths+1)/2) * line_width;
        x_l = cx - L/2;
        x_r = cx + L/2;
        if mod(p, 2) == 1
            pts(idx, :) = [x_l, y_curr, z, feedrate, h_layer]; idx = idx+1;
            pts(idx, :) = [x_r, y_curr, z, feedrate, h_layer]; idx = idx+1;
        else
            pts(idx, :) = [x_r, y_curr, z, feedrate, h_layer]; idx = idx+1;
            pts(idx, :) = [x_l, y_curr, z, feedrate, h_layer]; idx = idx+1;
        end
    end
    if mod(layer, 2) == 0, pts = flipud(pts); end   % 偶数层反向, 层间平滑
    
    fprintf(fid, '%d\n', size(pts, 1));
    for k = 1:size(pts, 1)
        fprintf(fid, '%.4f %.4f %.4f %.4f %.4f\n', ...
            pts(k,1), pts(k,2), pts(k,3), pts(k,4), pts(k,5));
    end
end

function write_zigzag_y(fid, cx, cy, L, num_paths, line_width, z, feedrate, h_layer, layer)
% Y 方向杆: 沿 y 走 zig-zag, x 方向并列 num_paths 条线
    pts = zeros(num_paths * 2, 5);
    idx = 1;
    for p = 1:num_paths
        x_curr = cx + (p - (num_paths+1)/2) * line_width;
        y_b = cy - L/2;
        y_t = cy + L/2;
        if mod(p, 2) == 1
            pts(idx, :) = [x_curr, y_b, z, feedrate, h_layer]; idx = idx+1;
            pts(idx, :) = [x_curr, y_t, z, feedrate, h_layer]; idx = idx+1;
        else
            pts(idx, :) = [x_curr, y_t, z, feedrate, h_layer]; idx = idx+1;
            pts(idx, :) = [x_curr, y_b, z, feedrate, h_layer]; idx = idx+1;
        end
    end
    if mod(layer, 2) == 0, pts = flipud(pts); end
    
    fprintf(fid, '%d\n', size(pts, 1));
    for k = 1:size(pts, 1)
        fprintf(fid, '%.4f %.4f %.4f %.4f %.4f\n', ...
            pts(k,1), pts(k,2), pts(k,3), pts(k,4), pts(k,5));
    end
end
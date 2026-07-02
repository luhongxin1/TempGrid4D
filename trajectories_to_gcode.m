function trajectories_to_gcode(input_filename, gcode_filename)

    %% 1. 定义常量和参数
    config.z_lift_speed = 10;
    config.travel_max_length_without_retract = 1;
    config.linear_advance_factor = 30;

    config.printer_profile = 'BambuLab_X1C';
    config.nozzle_width = 0.4;
    config.line_width = 0.4;
    config.retract_speed = 30;
    config.travel_speed = 120;
    config.flow_multiplier = 1;
    config.bed_temp = 50;
    config.extruder_temp = 210;
    
    config.filament_diameter = 1.75;
    config.filament_priming = 0.8;
    config.z_lift = 0.4;
    
    % 确定配置文件路径
    current_dir = fileparts(mfilename('fullpath'));
    printer_path_head = fullfile(current_dir, 'printers', config.printer_profile);
    
    files.header = fullfile(printer_path_head, 'header.gcode');
    files.footer = fullfile(printer_path_head, 'footer.gcode');
    files.features = fullfile(printer_path_head, 'features.lua');
    
    if ~exist(files.header, 'file')
        error('找不到配置文件: %s', files.header);
    end

    %% 2. 读取轨迹文件
    trajectories = read_trajectories(input_filename);
    
    if isempty(trajectories)
        warning('没有读取到有效的轨迹数据。');
        return;
    end

    %% 3. 计算对象边界 (Bounding Box)
    first_traj = trajectories{1};
    object_max_xy = first_traj(1, 1:3); 
    object_min_xy = first_traj(1, 1:3);

    for i = 1:length(trajectories)
        traj = trajectories{i};
        object_max_xy = max([object_max_xy; max(traj(:, 1:3), [], 1)], [], 1);
        object_min_xy = min([object_min_xy; min(traj(:, 1:3), [], 1)], [], 1);
    end

    %% 4. 读取配置模板
    header_str = fileread(files.header);
    footer_str = fileread(files.footer);
    features_str = fileread(files.features);

    %% 5. 处理 Features 和 Header
    bed_size_xy = features_get_bed_size_xy(features_str);
    
    header_str = strrep(header_str, '<HBPTEMP>', sprintf('%d', round(config.bed_temp)));
    header_str = strrep(header_str, '<TOOLTEMP>', sprintf('%d', round(config.extruder_temp)));
    header_str = strrep(header_str, '<BEDLVL>', 'G0 F6200 X0 Y0');
    header_str = strrep(header_str, '<NOZZLE_DIAMETER>', num2str(config.nozzle_width));
    
    accel_block = sprintf([...
        '\nM201 X1000 Y1000 Z1000 E5000 ; sets maximum accelerations, mm/sec^2\n' ...
        'M203 X200 Y200 Z12 E120 ; sets maximum feedrates, mm/sec\n' ...
        'M204 P1250 R1250 T1250 ; sets acceleration (P, T) and retract acceleration (R), mm/sec^2\n' ...
        'M205 X8 Y8 Z0.4 E1.5 ; sets the jerk limits, mm/sec\n' ...
        'M205 S0 T0 ; sets the minimum extruding and travel feed rate, mm/sec\n' ...
        '    ']);
    header_str = strrep(header_str, '<ACCELERATIONS>', accel_block);
    
    header_str = strrep(header_str, '<FILAMENT>', num2str(config.linear_advance_factor));

    max_dim = object_max_xy(1:3) - object_min_xy(1:3);
    header_str = strrep(header_str, '<MAX_X>', num2str(max_dim(1)));
    header_str = strrep(header_str, '<MAX_Y>', num2str(max_dim(2)));
    header_str = strrep(header_str, '<MAX_Z>', num2str(max_dim(3)));

    %% 6. 生成 G-code 并写入文件
    fid = fopen(gcode_filename, 'w', 'n', 'UTF-8');
    if fid == -1
        error('无法写入输出文件: %s', gcode_filename);
    end
    
    fprintf(fid, '%s', header_str);
    
    total_dist = 0;
    prev_point = [];

    for i = 1:length(trajectories)
        trajectory = trajectories{i};
        current_start_point = trajectory(1, 1:3);
        
        if isempty(prev_point)
            gcode_str = travel_to(current_start_point, config);
            fprintf(fid, '%s', gcode_str);
        else
            gcode_str = travel(prev_point, current_start_point, config);
            fprintf(fid, '%s', gcode_str);
        end
        
        prev_point = current_start_point;

        for j = 1:size(trajectory, 1)
            point = trajectory(j, :);
            current_xyz = point(1:3);
            feedrate = point(4);
            current_layer_height = point(5); % [核心修复] 提取由前面传进来的真实动态层高
            
            dist = norm(current_xyz - prev_point);
            total_dist = total_dist + dist;
            
            % [核心修复] 使用 current_layer_height 替代写死的 config.layer_height 计算挤出量
            extrusion_length = compute_extrusion_length(...
                config.line_width, dist, config.filament_diameter, ...
                current_layer_height, config.flow_multiplier);
            
            fprintf(fid, 'G1 F%d X%.3f Y%.3f Z%.4f E%.5f\n', ...
                round(feedrate), point(1), point(2), point(3), extrusion_length);
            
            prev_point = current_xyz;
        end
    end
    
    fprintf(fid, '%s', footer_str);
    fclose(fid);
end

%% 辅助函数

function e_len = compute_extrusion_length(width, local_length, fil_diameter, layer_height, flow_multiplier)
    crsec = pi * fil_diameter^2 / 4.0;
    v_mm3 = local_length * ((width - layer_height) * layer_height + pi * (layer_height / 2)^2);
    e_len = flow_multiplier * v_mm3 / crsec;
end

function bed_size = features_get_bed_size_xy(features_str)
    is_circular = ~isempty(strfind(features_str, 'bed_circular  = true')) || ...
                  ~isempty(strfind(features_str, 'bed_circular = true'));
    
    if ~is_circular
        tokens_x = regexp(features_str, 'bed_size_x_mm\s*=\s*([\d\.]+)', 'tokens', 'once');
        bed_size_x = ternary(~isempty(tokens_x), @()str2double(tokens_x{1}), 256);
        
        tokens_y = regexp(features_str, 'bed_size_y_mm\s*=\s*([\d\.]+)', 'tokens', 'once');
        bed_size_y = ternary(~isempty(tokens_y), @()str2double(tokens_y{1}), 256);
        
        bed_size = [bed_size_x, bed_size_y];
    else
        tokens_r = regexp(features_str, 'bed_radius\s*=\s*([\d\.]+)', 'tokens', 'once');
        bed_radius = ternary(~isempty(tokens_r), @()str2double(tokens_r{1}), 100);
        bed_size = [bed_radius, bed_radius] * 2;
    end
end

function val = ternary(cond, true_val_func, false_val)
    if cond
        if isa(true_val_func, 'function_handle')
            val = true_val_func();
        else
            val = true_val_func;
        end
    else
        val = false_val;
    end
end

function str = travel(point_start, point_end, config)
    dist = norm(point_end - point_start);
    str = '';
    
    if dist < config.travel_max_length_without_retract
        str = [str, sprintf(';travel\n')];
        str = [str, sprintf('G0 F%d X%.3f Y%.3f Z%.2f\n', ...
            round(config.travel_speed * 60), point_end(1), point_end(2), point_end(3))];
    else
        point_z_lifted = max(point_end(3), point_start(3)) + config.z_lift;
        
        direction = (point_end - point_start) / dist;
        intermediate1 = point_start + config.z_lift * direction;
        intermediate2 = point_end - config.z_lift * direction;
        
        str = [str, sprintf(';retract\n')];
        e_len = -config.filament_priming;
        str = [str, sprintf('G1 F%d E%.5f\n', round(config.retract_speed * 60), e_len)];
        
        str = [str, sprintf(';travel\n')];
        str = [str, sprintf('G0 F%d X%.3f Y%.3f Z%.2f\n', ...
            round(config.retract_speed * 60), intermediate1(1), intermediate1(2), point_z_lifted)];
        str = [str, sprintf('G0 F%d X%.3f Y%.3f Z%.2f\n', ...
            round(config.travel_speed * 60), intermediate2(1), intermediate2(2), point_z_lifted)];
        str = [str, sprintf('G0 F%d X%.3f Y%.3f Z%.2f\n', ...
            round(config.retract_speed * 60), point_end(1), point_end(2), point_end(3))];
            
        str = [str, sprintf(';prime\n')];
        e_len = config.filament_priming;
        str = [str, sprintf('G1 F%d E%.5f\n', round(config.retract_speed * 60), e_len)];
    end
end

function str = travel_to(point_end, config)
    str = '';
    str = [str, sprintf(';retract\n')];
    e_len = config.filament_priming;
    str = [str, sprintf('G1 F%d E%.5f\n', round(config.retract_speed * 60), -e_len)];
    
    str = [str, sprintf(';travel\n')];
    str = [str, sprintf('G0 F%d X%.3f Y%.3f Z%.2f\n', ...
        round(config.travel_speed * 60), point_end(1), point_end(2), point_end(3) + config.z_lift)];
    str = [str, sprintf('G0 F%d X%.3f Y%.3f Z%.2f\n', ...
        round(config.retract_speed * 60), point_end(1), point_end(2), point_end(3))];
        
    str = [str, sprintf(';prime\n')];
    str = [str, sprintf('G1 F%d E%.5f\n', round(config.retract_speed * 60), e_len)];
end

function paths = read_trajectories(filename)
    paths = {};
    fprintf('Reading file %s\n', filename);
    
    fid = fopen(filename, 'r');
    if fid == -1
        error('Cannot open file: %s', filename);
    end
    
    skip_pattern = '^\s*\[[\d\s]+\]\s*$';
    
    while ~feof(fid)
        line = strtrim(fgetl(fid));
        while ~isempty(line) && ~isempty(regexp(line, skip_pattern, 'once'))
            if feof(fid), break; end
            line = strtrim(fgetl(fid));
        end
        if isempty(line) && feof(fid), break; end
        
        if ~isempty(regexp(line, '^\d+$', 'once'))
            num_vertices = str2double(line);
            
            % [核心修复] 将矩阵初始化为5列，用于容纳动态层高
            current_path = zeros(num_vertices, 5);
            valid_path = true;
            
            for k = 1:num_vertices
                if feof(fid)
                    valid_path = false; 
                    break; 
                end
                line = strtrim(fgetl(fid));
                
                while ~isempty(line) && ~isempty(regexp(line, skip_pattern, 'once'))
                    if feof(fid), break; end
                    line = strtrim(fgetl(fid));
                end
                
                if isempty(line) && feof(fid)
                    valid_path = false;
                    break; 
                end
                
                coords = sscanf(line, '%f');
                
                % [核心修复] 支持读取第5列数据(层高)；如果是旧数据文件，用0.1默认值兜底
                if length(coords) >= 5
                   current_path(k, :) = coords(1:5)';
                elseif length(coords) >= 4
                   current_path(k, :) = [coords(1:4)', 0.1];
                end
            end
            
            if valid_path && num_vertices > 0
                paths{end+1} = current_path; %#ok<AGROW>
            end
        end
    end
    fclose(fid);
end
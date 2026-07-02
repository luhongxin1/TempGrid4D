% summarize_gcode_temperature_program
% Read-only utility for checking the temperature-programmed G-code files.

repo_root = fileparts(fileparts(mfilename('fullpath')));
files = dir(fullfile(repo_root, '*.gcode'));

if isempty(files)
    error('No .gcode files found in %s', repo_root);
end

fprintf('\nTemperature-programmed G-code summary\n');
fprintf('Repository: %s\n\n', repo_root);
fprintf('%-26s %10s %10s %10s %10s  %s\n', ...
    'File', 'Injected', 'M109', 'G4_P', 'Layers', 'Injected temperatures (deg C)');
fprintf('%s\n', repmat('-', 1, 100));

for i = 1:numel(files)
    file_path = fullfile(files(i).folder, files(i).name);
    txt = fileread(file_path);
    lines = regexp(txt, '\r\n|\n|\r', 'split');

    injected_temps = [];
    n_m109 = 0;
    n_g4 = 0;
    n_layers = 0;

    for j = 1:numel(lines)
        line = strtrim(lines{j});

        if startsWith(line, 'M109 S')
            n_m109 = n_m109 + 1;
        end

        if startsWith(line, 'G4 P')
            n_g4 = n_g4 + 1;
        end

        if ~isempty(regexp(line, '^; --- Layer \d+ Start ---$', 'once'))
            n_layers = n_layers + 1;
        end

        tok = regexp(line, '^; --- M109 Injection: Nozzle -> ([\d.]+) C ---$', ...
            'tokens', 'once');
        if ~isempty(tok)
            injected_temps(end + 1) = str2double(tok{1}); %#ok<SAGROW>
        end
    end

    unique_temps = unique(injected_temps);
    temp_str = sprintf('%g ', unique_temps);
    temp_str = strtrim(temp_str);
    if isempty(temp_str)
        temp_str = 'none';
    end

    fprintf('%-26s %10d %10d %10d %10d  %s\n', ...
        files(i).name, numel(injected_temps), n_m109, n_g4, n_layers, temp_str);
end

fprintf('\nInjected = marked post-processing blocks of the form ');
fprintf('"; --- M109 Injection: Nozzle -> ... C ---".\n');

clear; close all; clc;

% ==========================================
% 1. 設定パネル (SIR = -50 dB まとめ)
% ==========================================
sir_val = -30;

% 手法ごとのファイル名のプレフィックス (5手法)
methods = {'1DASIC', '2DASIC', 'WoXbEst', '1Est', '2Est'};

% 凡例表示用の手法名
method_names = { ...
    'Type 1 (1-stage)', ...
    'Type 1 (2-stage)', ...
    'Naive CSI', ...
    'Type 2 (1-stage)', ...
    'Type 2 (2-stage)'};

% 色・線種・マーカーの設定
% 既存3手法の色は元のコードと統一、Type 1用に青・紫を追加
colors = {'b', 'r', '#77AC30', 'c', '#D95319'};
line_styles = {'-', '-', '-', '-', '-'};
marker_style = '^'; % SIR = -50 dB のマーカーで統一

% 保存するファイル名
out_filename = 'WindowSize_BER_SIR-50.eps';

% ==========================================
% 2. .figファイルからのデータ抽出
% ==========================================
dataX = cell(1, length(methods));
dataY = cell(1, length(methods));

for m = 1:length(methods)
    filename = sprintf('%sSir%d.fig', methods{m}, sir_val);
    if exist(filename, 'file')
        fig = openfig(filename, 'invisible');
        ax = gca(fig);
        lines = findobj(ax, 'Type', 'line');
        for i = 1:length(lines)
            dataX{m} = get(lines(i), 'XData');
            dataY{m} = get(lines(i), 'YData');
        end
        close(fig);
    else
        fprintf('警告: %s が見つかりません。\n', filename);
    end
end

% ==========================================
% 3. プロット処理
% ==========================================
figure('Position', [1, 71, 813, 725]);
set(gca, 'YScale', 'log');
hold on;

h_legend_items = [];
legend_strs = {};

for m = 1:length(methods)
    if ~isempty(dataX{m})
        x_plot = dataX{m};
        y_plot = dataY{m};
        
        % BERが0の値をNaNに置き換えて対数グラフの破綻を防ぐ
        y_plot(y_plot == 0) = NaN;
        
        % もしType 1の.figが1点のみのデータだった場合、水平線として描画
        if isscalar(x_plot)
            x_plot = [1, 16];
            y_plot = [y_plot, y_plot];
        end
        
        h = semilogy(x_plot, y_plot, ...
            'Color', colors{m}, ...
            'Marker', marker_style, ...
            'LineStyle', line_styles{m}, ...
            'LineWidth', 2.5, ...
            'MarkerSize', 20, ...
            'MarkerFaceColor', 'w');
        
        h_legend_items = [h_legend_items, h]; %#ok<AGROW>
        legend_strs{end+1} = method_names{m}; %#ok<AGROW>
    end
end

% ==========================================
% 4. グラフの装飾と凡例設定
% ==========================================
grid on;
box on;

axis([0 16 10^-5 1]);

set(gca, 'LineWidth', 2, 'FontSize', 29, 'FontName', 'Times New Roman', ...
    'YScale', 'log', 'XTick', 0:2:16, 'YTick', 10.^(-5:1:0), 'Layer', 'top');

xlabel('Window size $W$', 'FontName', 'Times New Roman', 'Interpreter', 'latex', 'FontSize', 30);
ylabel('BER', 'FontName', 'Times New Roman', 'FontSize', 30);

lgd = legend(h_legend_items, legend_strs, ...
    'FontSize', 25, 'FontName', 'Times New Roman', 'Interpreter', 'latex');
lgd.NumColumns = 1;
lgd.Location = 'southeast'; % プロットと被る場合は 'southwest' 等に調整

axis square;
hold off;

% 保存する場合（EPS / PNG）
% exportgraphics(gcf, out_filename, 'ContentType', 'vector');
% exportgraphics(gcf, 'WindowSize_BER_SIR-50.png', 'Resolution', 300);
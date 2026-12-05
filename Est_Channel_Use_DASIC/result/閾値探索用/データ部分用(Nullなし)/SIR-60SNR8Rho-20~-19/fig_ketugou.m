clear;
clc;

% 読み込む .fig ファイルのリスト
fig_files = [
    "Type1(1stage).fig", ...
    "Type1(2stage).fig", ...
    "Type2(1stage)1goto.fig", ...
    "Type2(2stage)1goto.fig"
];

% 色の指定
colors_type1 = {'b', 'r'};
colors_type2 = {'c', '#D95319'};
colors = [colors_type1, colors_type2];

% マーカーの指定 (1段: 'o', 2段: 'square')
markers = {'o', 'square', 'o', 'square'};

% データ格納用セル配列
xData = cell(1, length(fig_files));
yData = cell(1, length(fig_files));

% 1〜4. 各 .fig ファイルからデータを抽出
for f = 1:length(fig_files)
    fig_tmp = openfig(fig_files(f), 'invisible');
    ax = gca;
    lines = findobj(ax, 'Type', 'line');
    
    for i = 1:length(lines)
        xData{f} = get(lines(i), 'XData');
        yData{f} = get(lines(i), 'YData');
        
        fprintf('%s (Line %d):\n', fig_files(f), i);
        disp('X Data:'); disp(xData{f});
        disp('Y Data:'); disp(yData{f});
    end
    close(fig_tmp);
end

% 5. まとめてプロット
figure('Position', [1, 71, 813, 725]);
hold on;

l = gobjects(1, length(fig_files));
for f = 1:length(fig_files)
    % ※縦軸を対数表示にしたい場合は plot を semilogy に変更してください
    l(f) = plot(xData{f}, yData{f}, ...
        'Color', colors{f}, ...
        'Marker', markers{f}, ...
        'LineStyle', '-', ...
        'LineWidth', 2, ...
        'MarkerSize', 14, ...
        'MarkerFaceColor', 'none');
end

grid on;
legend('Type 1 (1-stage)', 'Type 1 (2-stage)', ...
       'Type 2 (1-stage)', 'Type 2 (2-stage)', ...
       'FontSize', 22, 'FontName', 'Times New Roman', 'Interpreter', 'latex');

lb(1) = xlabel('Residual SI power (true value)', 'Interpreter', 'latex');
lb(2) = ylabel('BER');

set(gca, 'LineWidth', 2, 'FontSize', 30, 'FontName', 'Times New Roman');
set(lb, 'FontSize', 30, 'FontName', 'Times New Roman');

% ※Nullあり条件などで軸範囲が変わるため一旦自動調整にしています。
% 拡大範囲を固定したい場合は以下のコメントを外して数値を調整してください。
% set(gca, 'XTick', 10:5:30, 'YTick', 0.001:0.001:0.005);
% axis([10 30 0.001 0.005]);
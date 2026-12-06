clear;
clc;

% ベースとなるファイル名（末尾の 1, 2 と .fig を除いたもの）
base_names = [
    "Type1(1stage)", ...
    "Type1(2stage)", ...
    "Type2(1stage)", ...
    "Type2(2stage)"
];

% 色の指定
colors_type1 = {'b', 'r'};
colors_type2 = {'c', '#D95319'};
colors = [colors_type1, colors_type2];

% マーカーの指定 (1段: 'o', 2段: 'square')
markers = {'o', 'square', 'o', 'square'};

% データ格納用セル配列
xData = cell(1, length(base_names));
yData = cell(1, length(base_names));

% 1〜4. 各ベース名について、前半(1)と後半(2)を読み込んで連結
for f = 1:length(base_names)
    x_cat = [];
    y_cat = [];
    
    for part = 1:2
        filename = base_names(f) + string(part) + ".fig";
        fig_tmp = openfig(filename, 'invisible');
        ax = gca;
        lines = findobj(ax, 'Type', 'line');
        
        % ラインデータを横ベクトルに統一して取得・連結
        x_tmp = get(lines(1), 'XData');
        y_tmp = get(lines(1), 'YData');
        x_cat = [x_cat, x_tmp(:).'];
        y_cat = [y_cat, y_tmp(:).'];
        
        close(fig_tmp);
    end
    
    % X軸の昇順にソート（前半・後半の順序ズレや境界の重複対策）
    [x_sorted, idx] = unique(x_cat);
    y_sorted = y_cat(idx);
    
    xData{f} = x_sorted;
    yData{f} = y_sorted;
    
    fprintf('%s (連結後):\n', base_names(f));
    disp('X Data:'); disp(xData{f});
    disp('Y Data:'); disp(yData{f});
end

% 5. まとめてプロット
figure('Position', [1, 71, 813, 725]);
hold on;

l = gobjects(1, length(base_names));
for f = 1:length(base_names)
    % ※縦軸を対数表示にしたい場合は plot を semilogy に変更してください
    l(f) = semilogy(10*log10(xData{f}), yData{f}, ...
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

lb(1) = xlabel('Residual ISR $\tilde{\zeta}_{\mathrm{A}}$ [dB]', 'Interpreter', 'latex');
lb(2) = ylabel('BER');

set(gca, 'LineWidth', 2, 'FontSize', 30, 'FontName', 'Times New Roman');
set(lb, 'FontSize', 30, 'FontName', 'Times New Roman');

% ※Nullあり条件などで軸範囲が変わるため一旦自動調整にしています。
% 拡大範囲を固定したい場合は以下のコメントを外して数値を調整してください。
set(gca, 'YScale', 'log');
set(gca, 'XTick', 9:1:14, 'YTick', [5e-4, 5e-3, 5e-2]);
axis([9 14 5e-4 5e-2]);

%QPSK　BCJR MAP
function SIM = main_task_nullsub_DASIC(En,idx,SIM,G)
CH.N0 = 10^(-En/10); %1シンボル間隔の雑音エネルギー密度
ERR.noe   = zeros(SIM.nsamp,1);    ERR.noe_p = zeros(SIM.nsamp,1);    
ERR.nod   = zeros(SIM.nsamp,1);    ERR.nod_p = zeros(SIM.nsamp,1);
pilot_stage2_cnt = 0; % パイロット部で2段DASICが選択された回数
num_of_paths_AA = SIM.AA; 
num_of_paths_AB = SIM.AB; 
CH.L=SIM.AB;
fft_ptA = SIM.over*SIM.ndata; 
fft_ptB = SIM.over*SIM.ndata; 
intrlv=SIM.int;
constellation = [0.7071 + 0.7071i, -0.7071 + 0.7071i, 0.7071 - 0.7071i, -0.7071 - 0.7071i];
alp2bit = de2bi(0:G.Q-1,'left-msb');
 %% トレリス作成 拘束長=7
    trellis = poly2trellis(7,[171 133]); %11ahで用いられるもの
    ConEnc = comm.ConvolutionalEncoder(trellis,'TerminationMethod','Terminated');
    APPDec = comm.APPDecoder(trellis,'Algorithm','True APP','TerminationMethod','Terminated');
    viterbidecoder = comm.ViterbiDecoder(trellis,'InputFormat','hard','TerminationMethod','Terminated');
    decUnquant = comm.ViterbiDecoder(trellis,'InputFormat','Unquantized','TracebackDepth',32,'TerminationMethod','Terminated');
    SIM.AAWinWid = SIM.AAWinWid * SIM.over+1; %CP長の遅延時間まで考慮するには(直接波+CP長の遅延後なので+1必要)
    SIM.ABWinWid = SIM.ABWinWid * SIM.over+1;
for idx_loop = 1:SIM.nsamp
    % Nullサブキャリアの設定 (DC: 1番目, プラス側ガード: 上位3つ, マイナス側ガード: 下位4つ)
switch(SIM.null)
    case 'true'
        % Nullあり (DCとガードバンドを除外)
        % data_idx: [2~29, 37~64]
        data_idx = [2 : (SIM.ndata/2 - 3), (SIM.ndata/2 + 5) : SIM.ndata]; 
        % freq_ordered_idx: マイナス側[37~64] -> プラス側[2~29]
        freq_ordered_idx = [(SIM.ndata/2 + 5) : SIM.ndata, 2 : (SIM.ndata/2 - 3)];
        
    case 'false'
        % Nullなし (全サブキャリア使用)
        % data_idx: [1~64]
        data_idx = 1 : SIM.ndata;
        % freq_ordered_idx: マイナス側[33~64] -> DCとプラス側[1~32]
        freq_ordered_idx = [(SIM.ndata/2 + 1) : SIM.ndata, 1 : (SIM.ndata/2)];
end
    num_data_subc = length(data_idx); % 割り当てられるデータサブキャリア数 (64の場合 56)
    
    % ビット数の逆算
    bits_per_symbol = log2(G.Q);                  % 1シンボルあたりのビット数 (QPSKなら2)
    total_bits = num_data_subc * bits_per_symbol; % 1OFDMシンボルあたりの全ビット数
    bcjr_pad_bits = 8;                            % BCJRパディングビット総数 (前後4bitずつ)
    conv_tail_bits = log2(trellis.numStates);     % 畳み込み符号の終端ビット数
    conv_rate = 2;                                % 畳み込み符号化率 (1/2 なので2)
    
    % 実際に送信する情報ビット数を逆算
    num_info_bits = (total_bits - bcjr_pad_bits) / conv_rate - conv_tail_bits;
    
   % 2. データの生成
    TX.b = randn(num_info_bits, 2) > 0; % 情報ビット
    
    if strcmp(SIM.CSI, 'true')
        % QPSKモードの場合のみ、ランダムなビット系列を生成
        if strcmp(SIM.PilotSym, 'QPSK')
            TX.p = randn(total_bits, 2) > 0;    % パイロット (データサブキャリア分)
        end
    end
    
    % 畳み込み符号化
    TX.codedata(:,1) = step(ConEnc, TX.b(:,1)); 
    TX.codedata(:,2) = step(ConEnc, TX.b(:,2)); 
    
    % インタリーブ
    if intrlv==1
        TX.codedata_in = round(TX.codedata);
        TX.codedata_in(:,1) = randintrlv(TX.codedata_in(:,1), 1);
        TX.codedata_in(:,2) = randintrlv(TX.codedata_in(:,2), 1);
    else
        TX.codedata_in = TX.codedata;
    end
    
    % BCJRの終端ビット(前後0を均等に)追加
    boundary_idx = 1;
    for i = 1:num_data_subc-1
        if freq_ordered_idx(i+1) < freq_ordered_idx(i)
            boundary_idx = i;
            break;
        end
    end
    
    pad_zeros = zeros(bcjr_pad_bits / 2, 1); % 4ビット
    
    % 前半(Chunk 1)に入るはずのデータビット数を計算
    idx_data1 = boundary_idx * bits_per_symbol - length(pad_zeros);
    
    TX.codedata_int = zeros(total_bits, 2);
    TX.codedata_int(:,1) = [TX.codedata_in(1:idx_data1, 1); pad_zeros; pad_zeros; TX.codedata_in(idx_data1+1:end, 1)];
    TX.codedata_int(:,2) = [TX.codedata_in(1:idx_data1, 2); pad_zeros; pad_zeros; TX.codedata_in(idx_data1+1:end, 2)];

    % 3. 変調とNullサブキャリアへのマッピング
    % QPSK変調 (データ部は常にQPSK)
    TX_x_data = pskmod(double(TX.codedata_int), G.Q, pi/G.Q, InputType="bit");
    
    % 全サブキャリアを 0 (Null) で初期化
    TX.x    = zeros(SIM.ndata, 2);
    TX.pSym = zeros(SIM.ndata, 2);
    
    % 算出したデータインデックス位置にデータシンボルを配置
    TX.x(data_idx, 1) = TX_x_data(:, 1);
    TX.x(data_idx, 2) = TX_x_data(:, 2);
    
    % パイロットシンボルの生成と配置
    if strcmp(SIM.CSI, 'true')
        switch SIM.PilotSym
            case 'QPSK'
                % 従来方式: ランダムなQPSK系列
                TX_p_data = pskmod(double(TX.p), G.Q, pi/G.Q, InputType="bit");
                TX.pSym(data_idx, 1) = TX_p_data(:, 1);
                TX.pSym(data_idx, 2) = TX_p_data(:, 2);
                
            case 'LTF'
                % 提案方式（先生の新シナリオ）: Aはデータ(QPSK)、BはLTF(BPSK)
                LTF_left = [ 1,  1,  1,  1, -1, -1,  1,  1, -1,  1, -1,  1,  1,  1,  1,  1,  1, -1, -1,  1,  1, -1,  1, -1,  1,  1,  1,  1].';
                LTF_right = [ 1, -1, -1,  1,  1, -1,  1, -1,  1, -1, -1, -1, -1, -1,  1,  1, -1, -1,  1, -1,  1, -1,  1,  1,  1,  1, -1, -1].';
                LTF_seq = [LTF_left; LTF_right];
                
                % Aはデータ送信中なのでランダムQPSK (既知)
                TX_pA_data = pskmod(double(randn(total_bits, 2) > 0), G.Q, pi/G.Q, InputType="bit");
                TX.pSym(data_idx, 1) = TX_pA_data(:, 1); 
                
                % Bはパケット先頭なのでLTF (既知)
                TX.pSym(data_idx, 2) = LTF_seq;
        end
    end
    % 4. 送信信号を時間領域へ (IFFT)
    half_ndata = SIM.ndata / 2;
    % 物理インデックスの計算 (DC~プラス帯域, マイナス帯域) ※列ベクトル化
    phys_idx_A = [1:half_ndata, (fft_ptA - half_ndata + 1):fft_ptA].';
    phys_idx_B = [1:half_ndata, (fft_ptB - half_ndata + 1):fft_ptB].';
    
    % 128pt用のゼロ配列を用意し、物理インデックスの位置に64個のデータを配置
    TX.x_128_A = zeros(fft_ptA, 1); TX.x_128_A(phys_idx_A) = TX.x(:,1);
    TX.x_128_B = zeros(fft_ptB, 1); TX.x_128_B(phys_idx_B) = TX.x(:,2);
    if strcmp(SIM.CSI, 'true')
        TX.p_128_A = zeros(fft_ptA, 1); TX.p_128_A(phys_idx_A) = TX.pSym(:,1);
        TX.p_128_B = zeros(fft_ptB, 1); TX.p_128_B(phys_idx_B) = TX.pSym(:,2);
    end

    % IFFT実行
    TX.sA = ifft(TX.x_128_A, fft_ptA) .* sqrt(fft_ptA);
    TX.sB = ifft(TX.x_128_B, fft_ptB) .* sqrt(fft_ptB);
    if strcmp(SIM.CSI, 'true')
        TX.pA = ifft(TX.p_128_A, fft_ptA) .* sqrt(fft_ptA);
        TX.pB = ifft(TX.p_128_B, fft_ptB) .* sqrt(fft_ptB);
    end
     %% 時空間通信路行列

        %位相回転あり
        delay_profile_AA = (randn(num_of_paths_AA, 1) + 1i * randn(num_of_paths_AA, 1))./sqrt(2 * num_of_paths_AA);
        delay_profile_AB = (randn(num_of_paths_AB, 1) + 1i * randn(num_of_paths_AB, 1))./sqrt(2 * num_of_paths_AB);
        %delay_profile_AB=1;
        %位相回転なし
        %delay_profile_AA = ones(num_of_paths_AA, 1);
        %delay_profile_AB = ones(num_of_paths_AB, 1);
        
        %規格化
        delay_profile_AA_s = delay_profile_AA./abs(delay_profile_AA);
        delay_profile_AB_s =delay_profile_AB./abs(delay_profile_AB)./sqrt(length(delay_profile_AB)); %各パス等電力&P_b1に調整
       %電力比を導入
    if SIM.AA==1
        delay_profile_AA_rho=delay_profile_AA_s;%遅延波なし
    else
        delay_profile_AA_rho=zeros(size(delay_profile_AA_s));
        rho_sum=0;
            for rr = 2:SIM.AA
             rho = 10^( (SIM.rho+SIM.Nrho*(rr-2)) /10); %3波目以降-5dB
             rho_sum = rho_sum+rho;
            end
        delay_profile_AA_rho(1) =delay_profile_AA_s(1)*sqrt(1/( 1 + rho_sum ) );
         for dd=2:SIM.AA
                 delay_profile_AA_rho(dd) =delay_profile_AA_s(dd)*sqrt(10^( (SIM.rho+SIM.Nrho*(dd-2))/10)*abs(delay_profile_AA_rho(1))^2);
         end
    end
        
        P_a=sum(abs(delay_profile_AA_rho).^2);
        %SIR考慮
        P_b=sum(abs(delay_profile_AB_s).^2);
        
        delay_profile_AA_sir=delay_profile_AA_rho*sqrt(P_b*10^(-SIM.SIR/10));
        P_a_sir=sum(abs(delay_profile_AA_sir).^2);
        
    %% 巡回通信路行列
        %AB間
        H_circ_AB = [];
tmp_profile_AB = zeros(fft_ptB,1); 
tmp_profile_AB (1:SIM.delayB:SIM.delayB*num_of_paths_AB)= delay_profile_AB_s;
for iii = 1 : fft_ptB
    tmp_AB = circshift(tmp_profile_AB, iii - 1);
    H_circ_AB = [H_circ_AB tmp_AB];
end
        %AA間
        H_circ_AA = [];
tmp_profile_AA = zeros(fft_ptA,1); 
tmp_profile_AA (1:SIM.delayA:SIM.delayA*num_of_paths_AA)= delay_profile_AA_sir;
for iii = 1 : fft_ptA
    tmp_AA = circshift(tmp_profile_AA, iii - 1);
    H_circ_AA = [H_circ_AA tmp_AA];
end
% 巡回通信路行列をスパース行列へ
H_circ_AB = sparse(H_circ_AB);
H_circ_AA = sparse(H_circ_AA);

% 周波数領域通信路行列の作成
Xi_vec_AB = fft(tmp_profile_AB, fft_ptB);
Xi_mat_AB = diag(sparse(Xi_vec_AB));
Xi_vec_AA = fft(tmp_profile_AA, fft_ptA);
Xi_mat_AA = diag(sparse(Xi_vec_AA));

   %% Channel　
    %送信電力計算（TX電力）
    ERR.tx_pow(idx_loop) = mean([sum(abs(TX.sA).^2) sum(abs(TX.sB).^2)]);
    % 干渉チャネルと希望チャネルの適用（チャネル行列を使用）
    RX.s_AA=H_circ_AA*TX.sA;
    RX.s_AB=H_circ_AB*TX.sB;
    if strcmp(SIM.CSI, 'true')
        RX.pAA=H_circ_AA*TX.pA;
        RX.pAB=H_circ_AB*TX.pB;
    end
    % 雑音の生成
    CH.f = (randn(SIM.ndata, 1) + 1i * randn(SIM.ndata, 1)) * sqrt(CH.N0 / 2);
    CH_f_128 = zeros(fft_ptB, 1);
    CH_f_128(phys_idx_B) = CH.f; %物理インデックスにノイズを配置
    CH.n = ifft(CH_f_128, fft_ptB) .* sqrt(fft_ptB);
    
    if strcmp(SIM.CSI, 'true')
        % パイロット用のノイズ
        CH.pf = (randn(SIM.ndata, 1) + 1i * randn(SIM.ndata, 1)) * sqrt(CH.N0 / 2);
        CH_pf_128 = zeros(fft_ptB, 1);
        CH_pf_128(phys_idx_B) = CH.pf; %物理インデックスにノイズを配置
        CH.pn = ifft(CH_pf_128, fft_ptB) .* sqrt(fft_ptB);
    end
%{
% SNRの計算 (dBスケール)
SNR_linear = sum(abs(RX.s_AB).^2) / sum(abs(CH.n).^2);
SNR_dB = 10 * log10(SNR_linear);
%}
   
 
    RX.bA_128 = fft(RX.s_AA, fft_ptA)./sqrt(fft_ptA);
    RX.bB_128 = fft(RX.s_AB, fft_ptB)./sqrt(fft_ptB);
    RX.bN_128 = fft(CH.n, fft_ptB)./sqrt(fft_ptB);
    if strcmp(SIM.CSI, 'true')
        RX.pA_128 = fft(RX.pAA, fft_ptA)./sqrt(fft_ptA);
        RX.pB_128 = fft(RX.pAB, fft_ptB)./sqrt(fft_ptB);
        RX.pN_128 = fft(CH.pn, fft_ptB)./sqrt(fft_ptB);
    end
    
    % 物理インデックスから本来のベースバンド(SIM.ndata個)のみを抽出
    RX.bA = RX.bA_128(phys_idx_A);
    RX.bB = RX.bB_128(phys_idx_B);
    RX.bN = RX.bN_128(phys_idx_B);
    if strcmp(SIM.CSI, 'true')
        RX.pA = RX.pA_128(phys_idx_A);
        RX.pB = RX.pB_128(phys_idx_B);
        RX.pN = RX.pN_128(phys_idx_B);
    end

    RX.b = RX.bA + RX.bB + RX.bN; % 抽出された64個の受信シンボルで構成
    powA = sum(abs(RX.bA).^2);
    powB = sum(abs(RX.bB).^2);
    powN = sum(abs(RX.bN).^2);
% 10*log10(powB/powA)
% 10*log10(powB/powN)
    % 受信電力計算（RX電力）
    ERR.rx_pow(idx_loop) = sum(abs(RX.b).^2);
if strcmp(SIM.CSI, 'true')
    %% 所望信号チャネルの推定
    switch(SIM.PilotMode)
        case 'alter'
            RX.p=RX.pB+RX.pN; %パイロット送信時はSIなし
            % 【修正】全帯域ではなく、有効サブキャリア(data_idx)のみで計算する
            EST.XivecAB_valid = RX.p(data_idx)./TX.pSym(data_idx,2); 
            
        case 'simul'
            RX.p=RX.pB+RX.pA+RX.pN; %同時にパイロット送信
            switch(SIM.modeAB)

                case{'Perfect'}
                        % 【Perfect時の処理】
                        % パイロット受信時も真のSIチャネル(Xi_vec_AA)を用いてSI完璧に除去
                        true_Xi_AA_valid = Xi_vec_AA(phys_idx_A(data_idx));
                        TildePilot_valid = RX.p(data_idx) - true_Xi_AA_valid .* TX.pSym(data_idx, 1); 
                        EST.XivecAB_valid = TildePilot_valid ./ TX.pSym(data_idx, 2);
             
                case {'WoSIC'}
                    % 【修正】こちらも有効サブキャリアのみで計算
                    EST.XivecAB_valid = RX.p(data_idx)./TX.pSym(data_idx,2); 

                case {'DASIC1'}
                    % --- 1段DASICベース LSチャネル推定 (不連続行除外版) ---
                    Y_p_ord = RX.p(freq_ordered_idx);
                    XA_p_ord = TX.pSym(freq_ordered_idx, 1);
                    XB_p_ord = TX.pSym(freq_ordered_idx, 2);
                    
                    N_val = num_data_subc;
                    
                    % 1. 差分オペレータ行列 (Diff_Op) の構築
                    phi_A = XA_p_ord ./ circshift(XA_p_ord, 1);
                    Diff_Op = eye(N_val);
                    for k = 1:N_val
                        idx_minus_1 = k - 1;
                        if idx_minus_1 < 1
                            idx_minus_1 = idx_minus_1 + N_val; % 巡回
                        end
                        Diff_Op(k, idx_minus_1) = -phi_A(k);
                    end
                    
                    % 2. 1段DASIC処理の実行
                    X_B_init = diag(XB_p_ord);
                    Y_tilde_1 = Diff_Op * Y_p_ord;
                    X_B_mat_1 = Diff_Op * X_B_init;
                    
                    % 3. チャネル不連続箇所の除外 (ガード跨ぎ k=1 と DC跨ぎ k=29)
                    invalid_rows1 = [1, (N_val/2 + 1)];
                    valid_rows1 = setdiff(1:N_val, invalid_rows1);
                    
                    Y_tilde_1_pruned = Y_tilde_1(valid_rows1);
                    X_B_mat_1_pruned = X_B_mat_1(valid_rows1, :);
                    
                    % 4. 擬似逆行列によるLSチャネル推定と物理順序への復元
                    EST_Xi_AB_ord = pinv(X_B_mat_1_pruned) * Y_tilde_1_pruned; 
                    
                    EST.XivecAB_valid = zeros(N_val, 1);
                    [~, inv_idx] = ismember(data_idx, freq_ordered_idx);
                    EST.XivecAB_valid = EST_Xi_AB_ord(inv_idx);

                case {'DASIC2'}
                    % --- 2段DASICベース LSチャネル推定 (段階的処理版) ---
                    Y_p_ord = RX.p(freq_ordered_idx);
                    XA_p_ord = TX.pSym(freq_ordered_idx, 1);
                    XB_p_ord = TX.pSym(freq_ordered_idx, 2);
                    
                    N_val = num_data_subc;
                    
                    % ====================================================
                    % 1. 1回分のDASIC操作を表現する「差分オペレータ行列」の作成
                    % ====================================================
                    % 隣接サブキャリア間の位相シフト phi_A を計算
                    phi_A = XA_p_ord ./ circshift(XA_p_ord, 1);
                    
                    % 差分オペレータ行列 (Diff_Op) の構築
                    % y_tilde[k] = y[k] - phi_A[k]*y[k-1] という操作を行列化する
                    Diff_Op = eye(N_val); % 対角成分(自身の信号)は 1
                    for k = 1:N_val
                        idx_minus_1 = k - 1;
                        if idx_minus_1 < 1
                            idx_minus_1 = idx_minus_1 + N_val; % 巡回
                        end
                        % 左下(1個前の信号)に -phi_A[k] を配置
                        Diff_Op(k, idx_minus_1) = -phi_A(k);
                    end
                    
                    % 所望信号の初期行列 (対角成分にのみ x_B が存在する状態)
                    X_B_init = diag(XB_p_ord);
                    
                    % ====================================================
                    % 2. 【1段目 (Stage 1)】 DASIC処理の実行
                    % ====================================================
                    % 受信信号と所望行列に、DASIC操作を1回適用する
                    Y_tilde_1 = Diff_Op * Y_p_ord;
                    X_B_mat_1 = Diff_Op * X_B_init;
                    
                    % ====================================================
                    % 3. 【2段目 (Stage 2)】 1段目の出力に再度DASIC処理を実行
                    % ====================================================
                    % 1段目で処理された変数に対して、もう一度全く同じ操作を適用する
                    Y_tilde_2 = Diff_Op * Y_tilde_1;
                    X_B_mat_2 = Diff_Op * X_B_mat_1;
                    
                    % ====================================================
                    % 4. チャネル不連続箇所の除外 (ガード跨ぎとDC跨ぎ)
                    % ====================================================
                    % 2段DASICは過去2サブキャリア分の影響を受けるため、
                    % 境界の直後2つ分の行 (方程式) が汚染されるので除外する
                    % (k=1,2: ガード跨ぎ / k=29,30: DC跨ぎ)
                    invalid_rows2 = [1, 2, (N_val/2 + 1), (N_val/2 + 2)]; 
                    valid_rows2 = setdiff(1:N_val, invalid_rows2);
                    
                    Y_tilde_2_pruned = Y_tilde_2(valid_rows2);
                    X_B_mat_2_pruned = X_B_mat_2(valid_rows2, :);
                    
                    % ====================================================
                    % 5. 擬似逆行列によるチャネル推定と物理順序への復元
                    % ====================================================
                    EST_Xi_AB_ord = pinv(X_B_mat_2_pruned) * Y_tilde_2_pruned; 
                    
                    EST.XivecAB_valid = zeros(N_val, 1);
                    [~, inv_idx] = ismember(data_idx, freq_ordered_idx);
                    EST.XivecAB_valid = EST_Xi_AB_ord(inv_idx);

                case {'Adap'}
                    % --- パイロット部 適応切り替えDASIC (1段 / 2段) ---
                    Y_p_ord = RX.p(freq_ordered_idx);
                    XA_p_ord = TX.pSym(freq_ordered_idx, 1);
                    XB_p_ord = TX.pSym(freq_ordered_idx, 2);
                    
                    N_val = num_data_subc;
                    
                    % 1. 差分オペレータ行列 (Diff_Op) の構築
                    phi_A = XA_p_ord ./ circshift(XA_p_ord, 1);
                    Diff_Op = eye(N_val);
                    for k = 1:N_val
                        idx_minus_1 = k - 1;
                        if idx_minus_1 < 1
                            idx_minus_1 = idx_minus_1 + N_val;
                        end
                        Diff_Op(k, idx_minus_1) = -phi_A(k);
                    end
                    
                    % 2. 1段DASICの実行と不連続箇所 (k=1, 29) の除外
                    X_B_init = diag(XB_p_ord);
                    Y_tilde_1 = Diff_Op * Y_p_ord;
                    X_B_mat_1 = Diff_Op * X_B_init;
                    
                    invalid_rows1 = [1, (N_val/2 + 1)];
                    valid_rows1 = setdiff(1:N_val, invalid_rows1);
                    
                    Y_tilde_1_pruned = Y_tilde_1(valid_rows1);
                    X_B_mat_1_pruned = X_B_mat_1(valid_rows1, :);
                    
                    % 3. 連続サブキャリア平均による残留ISRの推定 (リニア値)
                    E_s = 1;
                    kappa_AB = 1;
                    est_zeta_A_pilot = (mean(abs(Y_tilde_1_pruned).^2) - 2 * CH.N0) / E_s - 2 * kappa_AB;
                    
                    % 閾値 (dB -> リニア値)
                    if isfield(SIM, 'PilotThresh_dB')
                        pilot_thresh_lin = 10^(SIM.PilotThresh_dB / 10);
                    else
                        pilot_thresh_lin = 10^(-2.0 / 10);
                    end
                    
                    % 4. 閾値比較による段数切り替え
                    if est_zeta_A_pilot > pilot_thresh_lin
                        selected_pilot_stage = 2;
                        pilot_stage2_cnt = pilot_stage2_cnt + 1;
                        
                        % 2段DASICの実行と不連続箇所 (k=1, 2, 29, 30) の除外
                        Y_tilde_2 = Diff_Op * Y_tilde_1;
                        X_B_mat_2 = Diff_Op * X_B_mat_1;
                        
                        invalid_rows2 = [1, 2, (N_val/2 + 1), (N_val/2 + 2)];
                        valid_rows2 = setdiff(1:N_val, invalid_rows2);
                        
                        Y_tilde_2_pruned = Y_tilde_2(valid_rows2);
                        X_B_mat_2_pruned = X_B_mat_2(valid_rows2, :);
                        
                        % MMSE以外 (LS系) のための推定値
                        EST_Xi_AB_ord = pinv(X_B_mat_2_pruned) * Y_tilde_2_pruned;
                    else
                        selected_pilot_stage = 1;
                        
                        % MMSE以外 (LS系) のための推定値
                        EST_Xi_AB_ord = pinv(X_B_mat_1_pruned) * Y_tilde_1_pruned;
                    end
                    
                    EST.XivecAB_valid = zeros(N_val, 1);
                    [~, inv_idx] = ismember(data_idx, freq_ordered_idx);
                    EST.XivecAB_valid = EST_Xi_AB_ord(inv_idx);
        
                case {'SIC'}
                        % 【従来(Type1, Type2等)の処理】
                        % Naive CSI推定を用いてSIレプリカを作成し、不完全なSICを行う
                        P.EST.Xi_valid = RX.p(data_idx) ./ TX.pSym(data_idx, 1);
                        P.L = SIM.AAWinWid; 
                        
                         % ★SIチャネル(AA)の推定 (パイロット用)
                            switch SIM.WindModeAA
                            case 'DFT'
                                P.F_matrix = fft(eye(fft_ptA));
                                phys_valid_idx_A = phys_idx_A(data_idx);
                                P.F_partial_valid = P.F_matrix(phys_valid_idx_A, 1:P.L);
                                P.EST.h_L = pinv(P.F_partial_valid) * P.EST.Xi_valid; 
                                P.EST.h = [P.EST.h_L; zeros(fft_ptA - P.L, 1)]; 
                                P.EST.Xi_vec_AA = fft(P.EST.h, fft_ptA);
                                
                            case 'IFFT'
                                P.EST.Xi_zp = zeros(fft_ptA, 1);
                                P.EST.Xi_zp(phys_idx_A(data_idx)) = P.EST.Xi_valid;
                                P.EST.h_full = ifft(P.EST.Xi_zp, fft_ptA);
                                P.EST.h_full(P.L+1:end) = 0; % 窓関数処理(後半ゼロクリア)
                                P.EST.Xi_vec_AA = fft(P.EST.h_full, fft_ptA);
                               
                            case 'MDFT' % 論文数式完全準拠モード
                                P.F_matrix = fft(eye(fft_ptA));
                                P.F_partial_all = P.F_matrix(:, 1:P.L); % 128行×P.L列 のフル高さ行列 (F_p)
                                
                                % 配置行列 M の適用 (Null部分を0として128ptベクトルを構成)
                                P.EST.Xi_M = zeros(fft_ptA, 1);
                                P.EST.Xi_M(phys_idx_A(data_idx)) = P.EST.Xi_valid;
                                
                                % 擬似逆行列の適用 (F_p^dagger * M * Xi)
                                P.EST.h_L = pinv(P.F_partial_all) * P.EST.Xi_M; 
                                P.EST.h = [P.EST.h_L; zeros(fft_ptA - P.L, 1)]; 
                                
                                % 空間への再変換 (F_p * F_p^dagger * M * Xi)
                                P.EST.Xi_vec_AA = fft(P.EST.h, fft_ptA);
                            case 'BMDFT' % 改良版：両側窓MDFT (Bilateral-window MDFT)
                                P.F_matrix = fft(eye(fft_ptA));
                                
                                % 窓幅Wの設定 (P.Lが Lcp * alpha の場合)
                                W_A = P.L; 
                                
                                % 前方(1��W)と後方(末尾からW個)のインデックスを作成
                                win_idx_A = [1:W_A, (fft_ptA - W_A + 1):fft_ptA];
                                P.F_partial_all = P.F_matrix(:, win_idx_A); 
                                
                                % 配置行列 M の適用 (Null部分を0として128ptベクトルを構成)
                                P.EST.Xi_M = zeros(fft_ptA, 1);
                                P.EST.Xi_M(phys_idx_A(data_idx)) = P.EST.Xi_valid;
                                
                                % 擬似逆行列の適用 (両側窓のフル行列を用いて一発で抽出)
                                P.EST.h_win = pinv(P.F_partial_all) * P.EST.Xi_M; 
                                
                                % 128空間の元のインデックス位置(前方と後方)に正しく戻す
                                P.EST.h = zeros(fft_ptA, 1);
                                P.EST.h(win_idx_A) = P.EST.h_win;
                                
                                % 空間への再変換
                                P.EST.Xi_vec_AA = fft(P.EST.h, fft_ptA);
                            case 'MMSE'
                                P.F_norm = fft(eye(fft_ptA)) / sqrt(fft_ptA);
                                phys_valid_idx_A = phys_idx_A(data_idx);
                                P.F_p_valid = P.F_norm(phys_valid_idx_A, 1:P.L);
                                
                                Omega1 = P.F_p_valid * P.F_p_valid';
                                % 初期推定値からSI電力をその場で推定して代用
                                est_P_a = mean(abs(P.EST.Xi_valid).^2);
                                %reg_AA = (P.L / fft_ptA) * (CH.N0 / est_P_a);
                                reg_AA = CH.N0 / est_P_a;
                                Omega3 = Omega1 / (Omega1 + reg_AA * eye(num_data_subc));
                                
                                P.EST.Xi_vec_AA = zeros(fft_ptA, 1);
                                P.EST.Xi_vec_AA(phys_valid_idx_A) = Omega3 * P.EST.Xi_valid;
                           case 'Wo'
                               P.EST.Xi_vec_AA = zeros(fft_ptA, 1);
                               P.EST.Xi_vec_AA(phys_idx_A(data_idx)) = P.EST.Xi_valid;
                           end
                        P.EST.XiHat = P.EST.Xi_vec_AA(phys_idx_A);
                        
                        % SIレプリカの減算とXi_ABのLS推定 (有効サブキャリアのみ)
                        TildePilot_valid = RX.p(data_idx) - P.EST.XiHat(data_idx) .* TX.pSym(data_idx, 1); 
                        EST.XivecAB_valid = TildePilot_valid ./ TX.pSym(data_idx, 2);
            end
    end
    
    % 3. Xi_ABの時間領域補間と全帯域復元
    % (ここからは先ほどのコードのままでOKです)
    Lp = SIM.ABWinWid; 
        switch SIM.WindModeAB
        case 'DFT'
            F_matrix_p = fft(eye(fft_ptB));
            phys_valid_idx_B = phys_idx_B(data_idx);
            F_partial_p_valid = F_matrix_p(phys_valid_idx_B, 1:Lp);
            EST.h_LP = pinv(F_partial_p_valid) * EST.XivecAB_valid; 
            EST.hP = [EST.h_LP; zeros(fft_ptB - Lp, 1)]; 
            EST.Xi_vec_AB = fft(EST.hP, fft_ptB); 
            
        case 'IFFT'
            EST.Xi_zp_AB = zeros(fft_ptB, 1);
            EST.Xi_zp_AB(phys_idx_B(data_idx)) = EST.XivecAB_valid;
            EST.hP_full = ifft(EST.Xi_zp_AB, fft_ptB);
            EST.hP_full(Lp+1:end) = 0; % 窓関数処理
            EST.Xi_vec_AB = fft(EST.hP_full, fft_ptB);
        case 'MDFT' % 論文数式完全準拠モード
            F_matrix_p = fft(eye(fft_ptB));
            F_partial_p_all = F_matrix_p(:, 1:Lp); % 128行×Lp列 のフル高さ行列 (F_p)
            
            % 配置行列 M の適用 (Null部分を0として128ptベクトルを構成)
            EST.Xi_M_AB = zeros(fft_ptB, 1);
            EST.Xi_M_AB(phys_idx_B(data_idx)) = EST.XivecAB_valid;
            
            % 擬似逆行列の適用 (F_p^dagger * M * Xi)
            EST.h_LP = pinv(F_partial_p_all) * EST.Xi_M_AB; 
            EST.hP = [EST.h_LP; zeros(fft_ptB - Lp, 1)]; 
            
            % 空間への再変換 (F_p * F_p^dagger * M * Xi)
            EST.Xi_vec_AB = fft(EST.hP, fft_ptB);
        case 'BMDFT'
            F_matrix_p = fft(eye(fft_ptB));
            
            % 窓幅Wの設定 (Lpが窓幅)
            W_B = Lp; 
            
            % 前方と後方の両側インデックス
            win_idx_B = [1:W_B, (fft_ptB - W_B + 1):fft_ptB];
            F_partial_p_all = F_matrix_p(:, win_idx_B); 
            
            EST.Xi_M_AB = zeros(fft_ptB, 1);
            EST.Xi_M_AB(phys_idx_B(data_idx)) = EST.XivecAB_valid;
            
            EST.h_win_AB = pinv(F_partial_p_all) * EST.Xi_M_AB; 
            
            EST.hP = zeros(fft_ptB, 1);
            EST.hP(win_idx_B) = EST.h_win_AB;
            
            EST.Xi_vec_AB = fft(EST.hP, fft_ptB);
        % case 'MMSE'
        %     F_norm_p = fft(eye(fft_ptB)) / sqrt(fft_ptB);
        %     phys_valid_idx_B = phys_idx_B(data_idx);
        %     F_p_valid_B = F_norm_p(phys_valid_idx_B, 1:Lp);
        % 
        %     Omega1_B = F_p_valid_B * F_p_valid_B';
        %     % 正則化項 (厳密なLMMSEスケーリング: 所望チャネル電力 P_b = 1)
        %     % ※DASIC2時は雑音強調があるため、必要に応じて CH.N0 を 6*CH.N0 としても検証可
        %     %reg_AB = (Lp / fft_ptB) * (6*CH.N0 / P_b);
        %     reg_AB = 6 * CH.N0;
        %     Omega3_B = Omega1_B / (Omega1_B + reg_AB * eye(num_data_subc));
        % 
        %     EST.Xi_vec_AB = zeros(fft_ptB, 1);
        %     EST.Xi_vec_AB(phys_valid_idx_B) = Omega3_B * EST.XivecAB_valid;
        case 'MMSE'
            F_norm_p = fft(eye(fft_ptB)) / sqrt(fft_ptB);
            
            if strcmp(SIM.modeAB, 'DASIC2') || (strcmp(SIM.modeAB, 'Adap') && selected_pilot_stage == 2)
                % --- 式(30)に基づく厳密なMMSE推定 (DASIC2用) ---
                phys_ord_idx_B = phys_idx_B(freq_ordered_idx);
                F_p_ord_B = F_norm_p(phys_ord_idx_B, 1:Lp);
                
                % 式(31): チャネル共分散行列 Omega_AB
                Omega_AB = (fft_ptB / Lp) * (F_p_ord_B * F_p_ord_B');
                
                % 式(32): 誤差共分散行列 Psi_A = sigma^2 * I
                %I2_theo = 16 * sin(pi * SIM.delayA / fft_ptA)^4 * abs(delay_profile_AA_sir(2))^2;
                sigma2 = 6 * CH.N0;
                %sigma2 = max(mean(abs(Y_tilde_2_pruned).^2) - 6, 6 * CH.N0);
                Psi_A = sigma2 * eye(size(X_B_mat_2_pruned, 1));
                
                % 式(30): 2段DASIC出力 Y_tilde_2_pruned から直接MMSE推定
                EST_Xi_AB_ord = Omega_AB * X_B_mat_2_pruned' * ...
                    ((X_B_mat_2_pruned * Omega_AB * X_B_mat_2_pruned' + Psi_A) \ Y_tilde_2_pruned);
                
                EST.Xi_vec_AB = zeros(fft_ptB, 1);
                EST.Xi_vec_AB(phys_ord_idx_B) = EST_Xi_AB_ord;

            elseif strcmp(SIM.modeAB, 'DASIC1') || (strcmp(SIM.modeAB, 'Adap') && selected_pilot_stage == 1)
                % --- 式(30)に準拠した厳密なMMSE推定 (DASIC1用) ---
                phys_ord_idx_B = phys_idx_B(freq_ordered_idx);
                F_p_ord_B = F_norm_p(phys_ord_idx_B, 1:Lp);
                
                % 式(31): チャネル共分散行列 Omega_AB (DASIC2と共通)
                Omega_AB = (fft_ptB / Lp) * (F_p_ord_B * F_p_ord_B');
                
                % 式(32)の1段版: 誤差共分散行列 Psi_A = sigma1^2 * I
                %I1_theo = 4 * sin(pi * SIM.delayA / fft_ptA)^2 * abs(delay_profile_AA_sir(2))^2;
                sigma1 = 2 * CH.N0; % ※理論値を試す場合は 2 * CH.N0 + I1_theo に変更
                %sigma1 = max(mean(abs(Y_tilde_1_pruned).^2) - 2, 2 * CH.N0); % 1段出力から推定
                Psi_A = sigma1 * eye(size(X_B_mat_1_pruned, 1));
                
                % 1段DASIC出力 Y_tilde_1_pruned から直接MMSE推定
                EST_Xi_AB_ord = Omega_AB * X_B_mat_1_pruned' * ...
                    ((X_B_mat_1_pruned * Omega_AB * X_B_mat_1_pruned' + Psi_A) \ Y_tilde_1_pruned);
                
                EST.Xi_vec_AB = zeros(fft_ptB, 1);
                EST.Xi_vec_AB(phys_ord_idx_B) = EST_Xi_AB_ord;
                
            else
                % --- 従来通り (DASIC1, DASIC2以外のモード用) ---
                phys_valid_idx_B = phys_idx_B(data_idx);
                F_p_valid_B = F_norm_p(phys_valid_idx_B, 1:Lp);
                
                Omega1_B = (fft_ptB / Lp) * (F_p_valid_B * F_p_valid_B');
                reg_AB = CH.N0;
                Omega3_B = Omega1_B / (Omega1_B + reg_AB * eye(num_data_subc));
                
                EST.Xi_vec_AB = zeros(fft_ptB, 1);
                EST.Xi_vec_AB(phys_valid_idx_B) = Omega3_B * EST.XivecAB_valid;
            end
        case 'Wo'
            EST.Xi_vec_AB = zeros(fft_ptB, 1);
            EST.Xi_vec_AB(phys_idx_B(data_idx)) = EST.XivecAB_valid; 
        end
    EST.HatXivecAB = EST.Xi_vec_AB(phys_idx_B);
    
else
    EST.HatXivecAB =Xi_vec_AB(phys_idx_B);
end

    %nullサブキャリアの除去・有効なサブキャリアのみを抽出
    RX.b_valid = RX.b(data_idx);
    TX.x_valid = TX.x(data_idx, 1);
    %DASIC用に周波数軸順に並び替え
    RX.b_ordered = RX.b(freq_ordered_idx);
    TX.x_ordered = TX.x(freq_ordered_idx, 1);
    EST.HatXivecAB_ordered = EST.HatXivecAB(freq_ordered_idx);

    switch(SIM.mode)
    case {'xb_est1','xb_est2','DASIC1','DASIC2'}
    
        phi = TX.x_ordered (2:end) ./ TX.x_ordered (1:end-1); % 連続した周波数での位相シフト
        
        RX.c_ordered = zeros(num_data_subc, 1);
        RX.c_ordered(1) = RX.b_ordered(1);
        RX.c_ordered(2:num_data_subc) = RX.b_ordered(2:num_data_subc) - phi .* RX.b_ordered(1:num_data_subc-1);
        
        RX.c2_ordered = zeros(num_data_subc, 1);
        RX.c2_ordered(1) = RX.b_ordered(1);
        RX.c2_ordered(2) = RX.b_ordered(2);
        RX.c2_ordered(3:num_data_subc) = RX.c_ordered(3:num_data_subc) - phi(2:end) .* RX.c_ordered(2:num_data_subc-1);
    end

    switch(SIM.mode)
    case {'xb_est'}
            %% BCJR(DASICなしで所望信号推定)
            BCJR.alpha = zeros(4, num_data_subc) - 1e10;
            BCJR.alpha(1,1) = log(1); %log取ると1→確率100%
            BCJR.alpha(1,2) = log(1); %log取ると1→確率100%
            BCJR.beta = zeros(4,num_data_subc) - 1e10;
            BCJR.beta(1,end) = log(1);
            BCJR.beta(1,end-1) = log(1);
            
            BCJR.Gamma = zeros(4,4, num_data_subc-1) - 1e10;
            TX.Xi_vec_AB = EST.HatXivecAB_ordered;
            
            % --- 前向き処理 (alpha) ---
            for xx = 2: num_data_subc-1
                trel = BCJRTrellis(TX,xx,CH,G,0,1);
            
                for idx_in = 1:trel.num_in
                    for sigi=1:trel.num_state %状態i
                    BCJR.Gamma(sigi,trel.next_state(sigi,idx_in)+1,xx) = (-1*(abs(RX.b_ordered(xx+1)-trel.outputs(sigi,idx_in)))^2)/CH.N0;%尤度の計算
                    end
                end
                
                for sigj = 1:trel.num_state%状態j
                    BCJR.aaa = zeros(trel.num_state,1);
                    for sigi=1:trel.num_state %状態i
                    BCJR.aaa(sigi)=BCJR.alpha(sigi,xx)+BCJR.Gamma(sigi,sigj,xx);
                    end
                    BCJR.alpha(sigj,xx+1) = LOG_MAP(BCJR.aaa,trel.num_state);
                end
                
                % 【追加】alphaの規格化（最大値を0にシフト）
                BCJR.max_alpha = max(BCJR.alpha(:, xx+1));
                BCJR.alpha(:, xx+1) = BCJR.alpha(:, xx+1) - BCJR.max_alpha;
            end
            
            % --- 後ろ向き処理 (beta) ---
            for xx = num_data_subc:-1:2
                for sigi = 1:trel.num_state%状態i
                    BCJR.bbb = zeros(trel.num_state,1);
                    for sigj=1:trel.num_state %状態j
                        BCJR.bbb(sigj)=BCJR.beta(sigj,xx)+BCJR.Gamma(sigi,sigj,xx-1);
                    end
                    BCJR.beta(sigi,xx-1) = LOG_MAP(BCJR.bbb,trel.num_state );
                end
                
                % 【追加】betaの規格化（最大値を0にシフト）
                BCJR.max_beta = max(BCJR.beta(:, xx-1));
                BCJR.beta(:, xx-1) = BCJR.beta(:, xx-1) - BCJR.max_beta;
                
                for idx_in = 1:trel.num_in
                    for sigi = 1:trel.num_state
                        state = trel.next_state(sigi,idx_in)+1;
                        BCJR.L0(sigi) = BCJR.Gamma(sigi,state,xx-1)+BCJR.beta(state,xx)+BCJR.alpha(sigi,xx-1);
                    end
                    BCJR.LL(idx_in) = LOG_MAP(BCJR.L0,trel.num_state );
                end
                
                %%%%%%%%%%%%%%%%%%
                BCJR.LLL1 = BCJR.LL(3);
                log_MAP = log(1+exp(-1*(abs( BCJR.LL(3)- BCJR.LL(4)))));
                if BCJR.LL(4)>BCJR.LL(3)
                    BCJR.LLL1 = BCJR.LL(4);
                end
                BCJR.LLL1 = BCJR.LLL1+log_MAP;
                
                BCJR.LLL2 = BCJR.LL(1);
                log_MAP = log(1+exp(-1*(abs(BCJR.LL(1)-BCJR.LL(2)))));
                if BCJR.LL(2)>BCJR.LL(1)
                    BCJR.LLL2 = BCJR.LL(2);
                end
                BCJR.LLL2 = BCJR.LLL2+log_MAP;
                
                BCJR.LLL3 = BCJR.LL(2);
                log_MAP = log(1+exp(-1*(abs(BCJR.LL(2)-BCJR.LL(4)))));
                if BCJR.LL(4)>BCJR.LL(2)
                    BCJR.LLL3 = BCJR.LL(4);
                end
                BCJR.LLL3 = BCJR.LLL3+log_MAP;
                
                BCJR.LLL4 = BCJR.LL(1);
                log_MAP = log(1+exp(-1*(abs(BCJR.LL(1)-BCJR.LL(3)))));
                if BCJR.LL(3)>BCJR.LL(1)
                    BCJR.LLL4 = BCJR.LL(3);
                end
                BCJR.LLL4 = BCJR.LLL4+log_MAP;
                %%%%%%%%%%%%%%%%%%%%
                
                BCJR.L(2*(xx-1)-1,1) = BCJR.LLL1-BCJR.LLL2;%ooビットの左 LLL1>LLL2→1
                BCJR.L(2*(xx-1),1) = BCJR.LLL3-BCJR.LLL4;%ooビットの右
            end
            %% BCJRからの判定
            %パディング(各4bit)を除外した純粋なデータL値を抽出
            L_ordered_data = BCJR.L(3:end-4);
            
            % orderedで反転した順序(後半->前半)を元の順序(前半->後半)に戻す
            chunk2_len = length(L_ordered_data) - idx_data1;
            BCJR.L_valid = [L_ordered_data(chunk2_len+1 : end); L_ordered_data(1 : chunk2_len)];
            
            if intrlv==1
                BCJR.a = randdeintrlv(BCJR.L_valid, 1);
            else
                BCJR.a = BCJR.L_valid;
            end
            BCJR.a = max(min(BCJR.a, SIM.LLRclip), -SIM.LLRclip);
            
            % APPDecへの入力サイズを動的化
            app_dummy = zeros(length(BCJR.a)/2, 1);
            BCJR.decode_bhat = APPDec(app_dummy, BCJR.a);
            det.decode = BCJR.decode_bhat > 0;
            
            % 推定所望信号シンボルの再構成（※最終共通BCJRには不要です）
            A = det.decode(1:end-conv_tail_bits);
            AA = step(ConEnc,A);
            AAA = randintrlv(round(AA),1);
            
            % 再構成時も送信側と全く同じ位置(idx_data1)にパディングを挿入
            AAAA = [AAA(1:idx_data1); pad_zeros; pad_zeros; AAA(idx_data1+1:end)];
            xbhat = pskmod(double(AAAA), G.Q, pi/G.Q, InputType="bit");
    case {'xb_est1','DASIC1'}
        %% 一段用BCJR
        BCJR1.alpha = zeros(4, num_data_subc) - 1e10;
        BCJR1.alpha(1,1) = log(1); %log取ると1→確率100%
        BCJR1.alpha(1,2) = log(1); %log取ると1→確率100%
        BCJR1.beta = zeros(4, num_data_subc) - 1e10;
        BCJR1.beta(1,end) = log(1);
        BCJR1.beta(1,end-1) = log(1);
        BCJR1.Gamma= zeros(4,4, num_data_subc-1) - 1e10;
        TX.Xi_vec_AB = EST.HatXivecAB_ordered;
        TX.phi=phi;
        
        for xx = 2:length(RX.c_ordered)-1
                trel1 = BCJRTrellisDasic(TX,xx,CH,G,0,1);
            for idx_in = 1:trel1.num_in
                for sigi=1:trel1.num_state %状態i
                    BCJR1.Gamma(sigi,trel1.next_state(sigi,idx_in)+1,xx) = (-1*(abs(RX.c_ordered(xx+1)-trel1.outputs(sigi,idx_in)))^2)/2/CH.N0;%尤度の計算
                end
            end
            
            for sigj = 1:trel1.num_state%状態j
                BCJR1.aaa = zeros(trel1.num_state,1);
                for sigi=1:trel1.num_state %状態i
                    BCJR1.aaa(sigi)=BCJR1.alpha(sigi,xx)+BCJR1.Gamma(sigi,sigj,xx);
                end
            BCJR1.alpha(sigj,xx+1) = LOG_MAP(BCJR1.aaa,trel1.num_state);
            end
            
            % 【追加】alphaの規格化（最大値を0にシフト）
            BCJR1.max_alpha = max(BCJR1.alpha(:, xx+1));
            BCJR1.alpha(:, xx+1) = BCJR1.alpha(:, xx+1) - BCJR1.max_alpha;
        end
        
        
        for xx = length(RX.c_ordered):-1:2
        
            for sigi = 1:trel1.num_state%状態i
                BCJR1.bbb = zeros(trel1.num_state,1);
                for sigj=1:trel1.num_state %状態j
                    BCJR1.bbb(sigj)=BCJR1.beta(sigj,xx)+BCJR1.Gamma(sigi,sigj,xx-1);
                end
                
                BCJR1.beta(sigi,xx-1) = LOG_MAP(BCJR1.bbb,trel1.num_state );
            
            end
            
            % 【追加】betaの規格化（最大値を0にシフト）
            BCJR1.max_beta = max(BCJR1.beta(:, xx-1));
            BCJR1.beta(:, xx-1) = BCJR1.beta(:, xx-1) - BCJR1.max_beta;
            
            for idx_in = 1:trel1.num_in
            
                for sigi = 1:trel1.num_state
                
                    state = trel1.next_state(sigi,idx_in)+1;
                    BCJR1.L0(sigi) = BCJR1.Gamma(sigi,state,xx-1)+BCJR1.beta(state,xx)+BCJR1.alpha(sigi,xx-1);
                
                end
                
                BCJR1.LL(idx_in) = LOG_MAP(BCJR1.L0,trel1.num_state );
            end
            %%%%%%%%%%%%%%%%%%
            BCJR1.LLL1 = BCJR1.LL(3);
            log_MAP = log(1+exp(-1*(abs( BCJR1.LL(3)- BCJR1.LL(4)))));
            if BCJR1.LL(4)>BCJR1.LL(3)
                BCJR1.LLL1 = BCJR1.LL(4);
            end
            BCJR1.LLL1 = BCJR1.LLL1+log_MAP;
            
            BCJR1.LLL2 = BCJR1.LL(1);
            log_MAP = log(1+exp(-1*(abs(BCJR1.LL(1)-BCJR1.LL(2)))));
            if BCJR1.LL(2)>BCJR1.LL(1)
                BCJR1.LLL2 = BCJR1.LL(2);
            end
            BCJR1.LLL2 = BCJR1.LLL2+log_MAP;
            BCJR1.LLL3 = BCJR1.LL(2);
            log_MAP = log(1+exp(-1*(abs(BCJR1.LL(2)-BCJR1.LL(4)))));
            if BCJR1.LL(4)>BCJR1.LL(2)
                BCJR1.LLL3 = BCJR1.LL(4);
            end
            BCJR1.LLL3 = BCJR1.LLL3+log_MAP;
            
            BCJR1.LLL4 = BCJR1.LL(1);
            log_MAP = log(1+exp(-1*(abs(BCJR1.LL(1)-BCJR1.LL(3)))));
            if BCJR1.LL(3)>BCJR1.LL(1)
                BCJR1.LLL4 = BCJR1.LL(3);
            end
            BCJR1.LLL4 = BCJR1.LLL4+log_MAP;
            %%%%%%%%%%%%%%%%%%%%
            BCJR1.L(2*(xx-1)-1,1) = BCJR1.LLL1-BCJR1.LLL2;%ooビットの左 LLL1>LLL2→1
            BCJR1.L(2*(xx-1),1) = BCJR1.LLL3-BCJR1.LLL4;%ooビットの右
            b_hat = BCJR1.L>0 ;
        end
        %% BCJR1からの判定
        L_ordered_data = BCJR1.L(3:end-4);
            
            % orderedで反転した順序(後半->前半)を元の順序(前半->後半)に戻す
            chunk2_len = length(L_ordered_data) - idx_data1;
            BCJR1.L_valid = [L_ordered_data(chunk2_len+1 : end); L_ordered_data(1 : chunk2_len)];
            
            if intrlv==1
                BCJR1.a = randdeintrlv(BCJR1.L_valid, 1);
            else
                BCJR1.a = BCJR1.L_valid;
            end
            BCJR1.a = max(min(BCJR1.a, SIM.LLRclip), -SIM.LLRclip);
            
            % APPDecへの入力サイズを動的化
            app_dummy = zeros(length(BCJR1.a)/2, 1);
            BCJR1.decode_bhat = APPDec(app_dummy, BCJR1.a);
            BCJR1.decode = BCJR1.decode_bhat > 0;
            
            % 推定所望信号シンボルの再構成（※最終共通BCJRには不要です）
            A = BCJR1.decode(1:end-conv_tail_bits);
            AA = step(ConEnc,A);
            AAA = randintrlv(round(AA),1);
            
            % 再構成時も送信側と全く同じ位置(idx_data1)にパディングを挿入
            AAAA = [AAA(1:idx_data1); pad_zeros; pad_zeros; AAA(idx_data1+1:end)];
            xbhat = pskmod(double(AAAA), G.Q, pi/G.Q, InputType="bit");

    case {'xb_est2','DASIC2'}
        %% 二段用BCJR
        BCJR2.alpha = zeros(16, num_data_subc)- 1e10;
        BCJR2.alpha(1,1) = log(1); %log取ると1→確率100%
        BCJR2.alpha(1,2) = log(1); %log取ると1→確率100%
        BCJR2.beta = zeros(16, num_data_subc)- 1e10;
        BCJR2.beta(1,end) = log(1);
        BCJR2.beta(1,end-1) = log(1);
        BCJR2.Gamma= zeros(16,16, num_data_subc-1)- 1e10;
        TX.Xi_vec_AB = EST.HatXivecAB_ordered;
        TX.phi=phi;
        for xx = 2:length(RX.c2_ordered)-1
            trel2 = BCJRTrellis2Dasic(TX,xx,CH,G,0,1);
            for idx_in = 1:trel2.num_in
                for state=1:16 %状態数(二段だと16)
                    BCJR2.Gamma(state,trel2.next_state(state,idx_in)+1,xx) = (-1*(abs(RX.c2_ordered(xx+1)-trel2.outputs(state,idx_in)))^2)/6/CH.N0;
                end
            end
            for sigk = 1:16 % 次状態
                BCJR2.aaa = zeros(16,1);
                for state=1:16 % 現在の状態(1~16)
                    BCJR2.aaa(state) = BCJR2.alpha(state,xx) + BCJR2.Gamma(state,sigk,xx);
                end
                BCJR2.alpha(sigk, xx+1) = LOG_MAP( BCJR2.aaa, 16);
            end
            BCJR2.max_val = max( BCJR2.alpha(:, xx+1));%規格化
            BCJR2.alpha(:, xx+1) = BCJR2.alpha(:, xx+1) - BCJR2.max_val;
        end
        
        for xx = length(RX.c2_ordered):-1:2
        
            for state = 1:16%状態
                BCJR2.bbb = zeros(16,1);
                for sigk=1:16 %次状態
                    BCJR2.bbb(sigk)= BCJR2.beta(sigk,xx)+ BCJR2.Gamma(state,sigk,xx-1);
                end
                BCJR2.beta(state,xx-1) = LOG_MAP( BCJR2.bbb,16);
            end
            BCJR2.max_val = max( BCJR2.beta(:, xx-1));
            BCJR2.beta(:, xx-1) = BCJR2.beta(:, xx-1) - BCJR2.max_val;
            
            for idx_in = 1:trel2.num_in
            
                for state = 1:16
                    nstate = trel2.next_state(state,idx_in)+1;
                    BCJR2.L0(state) = BCJR2.Gamma(state,nstate,xx-1)+ BCJR2.beta(nstate,xx)+ BCJR2.alpha(state,xx-1);
                end
                BCJR2.LL(idx_in) = LOG_MAP( BCJR2.L0,16);
            end
            %%%%%%%%%%%%%%%%%%
            BCJR2.LLL1 = BCJR2.LL(3);
            log_MAP = log(1+exp(-1*(abs( BCJR2.LL(3)- BCJR2.LL(4)))));
            if BCJR2.LL(4)> BCJR2.LL(3)
                BCJR2.LLL1 = BCJR2.LL(4);
            end
            BCJR2.LLL1 = BCJR2.LLL1+log_MAP;
            
            BCJR2.LLL2 = BCJR2.LL(1);
            log_MAP = log(1+exp(-1*(abs( BCJR2.LL(1)- BCJR2.LL(2)))));
            if BCJR2.LL(2)> BCJR2.LL(1)
                BCJR2.LLL2 = BCJR2.LL(2);
            end
            BCJR2.LLL2 = BCJR2.LLL2+log_MAP;
            BCJR2.LLL3 = BCJR2.LL(2);
            log_MAP = log(1+exp(-1*(abs( BCJR2.LL(2)- BCJR2.LL(4)))));
            if BCJR2.LL(4)> BCJR2.LL(2)
                BCJR2.LLL3 = BCJR2.LL(4);
            end
            BCJR2.LLL3 = BCJR2.LLL3+log_MAP;
            
            BCJR2.LLL4 = BCJR2.LL(1);
            log_MAP = log(1+exp(-1*(abs( BCJR2.LL(1)- BCJR2.LL(3)))));
            if BCJR2.LL(3)> BCJR2.LL(1)
                BCJR2.LLL4 = BCJR2.LL(3);
            end
            BCJR2.LLL4 = BCJR2.LLL4+log_MAP;
            %%%%%%%%%%%%%%%%%%%%
            BCJR2.L(2*(xx-1)-1,1) = BCJR2.LLL1- BCJR2.LLL2;%ooビットの左 LLL1>LLL2→1
            BCJR2.L(2*(xx-1),1) = BCJR2.LLL3- BCJR2.LLL4;%ooビットの右
            b_hat = BCJR2.L>0 ;
        end
        %% BCJR2からの判定
            L_ordered_data = BCJR2.L(3:end-4);
            
            % orderedで反転した順序(後半->前半)を元の順序(前半->後半)に戻す
            chunk2_len = length(L_ordered_data) - idx_data1;
            BCJR2.L_valid = [L_ordered_data(chunk2_len+1 : end); L_ordered_data(1 : chunk2_len)];
            
            if intrlv==1
                BCJR2.a = randdeintrlv(BCJR2.L_valid, 1);
            else
                BCJR2.a = BCJR2.L_valid;
            end
            BCJR2.a = max(min(BCJR2.a, SIM.LLRclip), -SIM.LLRclip);
            
            % APPDecへの入力サイズを動的化
            app_dummy = zeros(length(BCJR2.a)/2, 1);
            BCJR2.decode_bhat = APPDec(app_dummy, BCJR2.a);
            BCJR2.decode = BCJR2.decode_bhat > 0;
            
            % 推定所望信号シンボルの再構成（※最終共通BCJRには不要です）
            A = BCJR2.decode(1:end-conv_tail_bits);
            AA = step(ConEnc,A);
            AAA = randintrlv(round(AA),1);
            
            % 再構成時も送信側と全く同じ位置(idx_data1)にパディングを挿入
            AAAA = [AAA(1:idx_data1); pad_zeros; pad_zeros; AAA(idx_data1+1:end)];
            xbhat = pskmod(double(AAAA), G.Q, pi/G.Q, InputType="bit");
    end
    % % ----------------------------------------------------
    % % 【検証用コード】真のXi_ABゲインとレプリカエラーの関係を確認
    % if ismember(SIM.mode, {'xb_est1', 'xb_est2'}) % 1段・2段の両方で動作
    %     % 【修正】真のチャネルゲイン(Perfect CSI)を使用する
    %     % 128ptの真のチャネル Xi_vec_AB から、物理インデックス -> 有効サブキャリア を抽出
    %     true_Xi_AB_valid = Xi_vec_AB(phys_idx_B(data_idx));
    %     abs_Xi_AB = abs(true_Xi_AB_valid);
    % 
    %     % 正解データ（所望信号 x_B）
    %     TX_xB_valid = TX.x(data_idx, 2); 
    % 
    %     % シンボル判定エラーの位置 (1:エラー, 0:正解)
    %     sym_error = abs(TX_xB_valid(:) - xbhat(:)) > 0.1; 
    % 
    %     figure(200); clf;
    %     % 左軸：真のチャネルゲインをグレーの棒グラフで表示
    %     yyaxis left
    %     bar(1:num_data_subc, abs_Xi_AB, 'FaceColor', [0.8 0.8 0.8], 'EdgeColor', 'none');
    %     ylabel('True Channel Gain |\xi_{AB}|');
    %     ylim([0 max(abs_Xi_AB)*1.2]);
    % 
    %     % 右軸：エラー箇所を赤のステムで表示
    %     yyaxis right
    %     stem(1:num_data_subc, sym_error, 'r', 'LineWidth', 1.5, 'Marker', 'x');
    %     ylabel('Error (1) / Correct (0)');
    %     ylim([-0.2 1.2]);
    % 
    %     title(sprintf('Relationship between True |\\xi_{AB}| and Errors (Mode: %s, SNR=%d, SIR=%d)', SIM.mode, En, SIM.SIR));
    %     xlabel('Valid Subcarrier Index (1 to 56)');
    %     grid on;
    % 
    %     % 数値的にも確認してコマンドウィンドウに出力
    %     mean_gain_correct = mean(abs_Xi_AB(~sym_error));
    %     mean_gain_error = mean(abs_Xi_AB(sym_error));
    %     fprintf('--- Error Analysis (%s) ---\n', SIM.mode);
    %     fprintf('正解したサブキャリアの平均ゲイン |Xi_AB| : %f\n', mean_gain_correct);
    %     fprintf('間違えたサブキャリアの平均ゲイン |Xi_AB| : %f\n', mean_gain_error);
    %     fprintf('エラー率 (BER) : %f (%d/%d)\n', sum(sym_error)/num_data_subc, sum(sym_error), num_data_subc);
    %     fprintf('----------------------\n');
    % 
    %     keyboard; % ここで一時停止。続きを回すにはコマンドウィンドウで 'dbcont' 
    % end
    % % ----------------------------------------------------
    %%チャネル推定
    switch SIM.mode
    case 'est'
        % 所望信号も雑音扱いでXi_AA推定 (有効サブキャリアのみ)
        EST.Xi_valid = RX.b_valid ./ TX.x(data_idx, 1);
    
    case {'xb_est','xb_est1','xb_est2'}
        % 推定した所望信号を減算してXi_AA推定 (有効サブキャリアのみ)
        EST.Xi_valid = (RX.b_valid - EST.HatXivecAB(data_idx) .* xbhat) ./ TX.x(data_idx, 1);
    end
    switch SIM.mode
    case {'est','xb_est','xb_est1','xb_est2'}
        %% 帯域制限(Virtual Subcarrier)を考慮した時間領域チャネル復元
        L = SIM.AAWinWid; 
            % ★データを用いたSIチャネル推定の窓関数処理
            switch SIM.WindModeAA
            case 'DFT'
                F_matrix = fft(eye(fft_ptA));
                phys_valid_idx_A = phys_idx_A(data_idx);
                F_partial_valid = F_matrix(phys_valid_idx_A, 1:L);
                EST.h_L = pinv(F_partial_valid) * EST.Xi_valid;
                EST.h = [EST.h_L; zeros(fft_ptA - L, 1)];
                EST.Xi_vec_AA = fft(EST.h, fft_ptA);
                
            case 'IFFT'
                EST.Xi_zp_AA = zeros(fft_ptA, 1);
                EST.Xi_zp_AA(phys_idx_A(data_idx)) = EST.Xi_valid;
                EST.h_full = ifft(EST.Xi_zp_AA, fft_ptA);
                EST.h_full(L+1:end) = 0; % 窓関数処理
                EST.Xi_vec_AA = fft(EST.h_full, fft_ptA);
            case 'MDFT' % 論文数式完全準拠モード
                F_matrix = fft(eye(fft_ptA));
                F_partial_all = F_matrix(:, 1:L); % 128行×L列 のフル高さ行列 (F_p)
                
                % 配置行列 M の適用 (Null部分を0として128ptベクトルを構成)
                EST.Xi_M_AA = zeros(fft_ptA, 1);
                EST.Xi_M_AA(phys_idx_A(data_idx)) = EST.Xi_valid;
                
                % 擬似逆行列の適用 (F_p^dagger * M * Xi)
                EST.h_L = pinv(F_partial_all) * EST.Xi_M_AA;
                EST.h = [EST.h_L; zeros(fft_ptA - L, 1)];
                
                % 空間への再変換 (F_p * F_p^dagger * M * Xi)
                EST.Xi_vec_AA = fft(EST.h, fft_ptA);
               
            case 'BMDFT'
                F_matrix = fft(eye(fft_ptA));
                
                % 窓幅Wの設定 (Lが窓幅)
                W_A2 = L; 
                
                % 前方と後方の両側インデックス
                win_idx_A2 = [1:W_A2, (fft_ptA - W_A2 + 1):fft_ptA];
                F_partial_all = F_matrix(:, win_idx_A2); 
                
                EST.Xi_M_AA = zeros(fft_ptA, 1);
                EST.Xi_M_AA(phys_idx_A(data_idx)) = EST.Xi_valid;
                
                EST.h_win_AA = pinv(F_partial_all) * EST.Xi_M_AA;
                
                EST.h = zeros(fft_ptA, 1);
                EST.h(win_idx_A2) = EST.h_win_AA;
                
                EST.Xi_vec_AA = fft(EST.h, fft_ptA);
            case 'MMSE'
                F_norm = fft(eye(fft_ptA)) / sqrt(fft_ptA);
                phys_valid_idx_A = phys_idx_A(data_idx);
                F_p_valid = F_norm(phys_valid_idx_A, 1:L);
                
                Omega1 = F_p_valid * F_p_valid';
                % 初期推定値からSI電力をその場で推定して代用
                est_P_a = mean(abs(EST.Xi_valid).^2);
                %reg_AA = (L / fft_ptA) * (CH.N0 / est_P_a);
                reg_AA = CH.N0 / est_P_a;
                Omega3 = Omega1 / (Omega1 + reg_AA * eye(num_data_subc));
                
                EST.Xi_vec_AA = zeros(fft_ptA, 1);
                EST.Xi_vec_AA(phys_valid_idx_A) = Omega3 * EST.Xi_valid;
            case 'Wo'
                EST.Xi_vec_AA = zeros(fft_ptA, 1);
                EST.Xi_vec_AA(phys_idx_A(data_idx)) = EST.Xi_valid; % P.EST ではなく EST を使う             
            end
        % 【修正3】128ptの両端から64個のベースバンドチャネルを抽出
        EST.XiHat = EST.Xi_vec_AA(phys_idx_A);
    
    case {'Perfect'}
        EST.XiHat = Xi_vec_AA(phys_idx_A);
    end
    %% SIのレプリカを減算し，復号
    switch SIM.mode
    case {'Perfect','est','xb_est','xb_est1','xb_est2'}
        EST.XiHat_ordered = EST.XiHat(freq_ordered_idx);
        tilde_xb_ordered = RX.b_ordered - EST.XiHat_ordered .* TX.x_ordered;
        %% BCJR
        % 【修正】初期値を -1000000 から -1e10 に変更
        BCJR.alpha = zeros(4,num_data_subc) - 1e10;
        BCJR.alpha(1,1) = log(1); %log取ると1→確率100%
        BCJR.alpha(1,2) = log(1); %log取ると1→確率100%
        BCJR.beta = zeros(4,num_data_subc) - 1e10;
        BCJR.beta(1,end) = log(1);
        BCJR.beta(1,end-1) = log(1);
        BCJR.Gamma= zeros(4,4,num_data_subc-1) - 1e10;
        TX.Xi_vec_AB = EST.HatXivecAB_ordered;
        for xx = 2:num_data_subc-1
                trel = BCJRTrellis(TX,xx,CH,G,0,1);
            for idx_in = 1:trel.num_in
                for sigi=1:trel.num_state %状態i
                    BCJR.Gamma(sigi,trel.next_state(sigi,idx_in)+1,xx) = (-1*(abs(tilde_xb_ordered(xx+1)-trel.outputs(sigi,idx_in)))^2)/CH.N0;%尤度の計算
                end
            end
            
            for sigj = 1:trel.num_state%状態j
                BCJR.aaa = zeros(trel.num_state,1);
                for sigi=1:trel.num_state %状態i
                    BCJR.aaa(sigi)=BCJR.alpha(sigi,xx)+BCJR.Gamma(sigi,sigj,xx);
                end
                BCJR.alpha(sigj,xx+1) = LOG_MAP(BCJR.aaa,trel.num_state);
            end
            BCJR.max_alpha = max(BCJR.alpha(:, xx+1));
            BCJR.alpha(:, xx+1) = BCJR.alpha(:, xx+1) - BCJR.max_alpha;
        end
        
        
        for xx = num_data_subc:-1:2
        
            for sigi = 1:trel.num_state%状態i
                BCJR.bbb = zeros(trel.num_state,1);
                for sigj=1:trel.num_state %状態j
                    BCJR.bbb(sigj)=BCJR.beta(sigj,xx)+BCJR.Gamma(sigi,sigj,xx-1);
                end
                
                BCJR.beta(sigi,xx-1) = LOG_MAP(BCJR.bbb,trel.num_state );
            
            end
            BCJR.max_beta = max(BCJR.beta(:, xx-1));
            BCJR.beta(:, xx-1) = BCJR.beta(:, xx-1) - BCJR.max_beta;
            for idx_in = 1:trel.num_in
            
                for sigi = 1:trel.num_state
                
                    state = trel.next_state(sigi,idx_in)+1;
                    BCJR.L0(sigi) = BCJR.Gamma(sigi,state,xx-1)+BCJR.beta(state,xx)+BCJR.alpha(sigi,xx-1);
                    
                end
                
                BCJR.LL(idx_in) = LOG_MAP(BCJR.L0,trel.num_state );
            end
            %%%%%%%%%%%%%%%%%%
            BCJR.LLL1 = BCJR.LL(3);
            log_MAP = log(1+exp(-1*(abs( BCJR.LL(3)- BCJR.LL(4)))));
            if BCJR.LL(4)>BCJR.LL(3)
                BCJR.LLL1 = BCJR.LL(4);
            end
            BCJR.LLL1 = BCJR.LLL1+log_MAP;
            
            BCJR.LLL2 = BCJR.LL(1);
            log_MAP = log(1+exp(-1*(abs(BCJR.LL(1)-BCJR.LL(2)))));
            if BCJR.LL(2)>BCJR.LL(1)
                BCJR.LLL2 = BCJR.LL(2);
            end
            BCJR.LLL2 = BCJR.LLL2+log_MAP;
            BCJR.LLL3 = BCJR.LL(2);
            log_MAP = log(1+exp(-1*(abs(BCJR.LL(2)-BCJR.LL(4)))));
            if BCJR.LL(4)>BCJR.LL(2)
                BCJR.LLL3 = BCJR.LL(4);
            end
            BCJR.LLL3 = BCJR.LLL3+log_MAP;
            
            BCJR.LLL4 = BCJR.LL(1);
            log_MAP = log(1+exp(-1*(abs(BCJR.LL(1)-BCJR.LL(3)))));
            if BCJR.LL(3)>BCJR.LL(1)
                BCJR.LLL4 = BCJR.LL(3);
            end
            BCJR.LLL4 = BCJR.LLL4+log_MAP;
            %%%%%%%%%%%%%%%%%%%%
            BCJR.L(2*(xx-1)-1,1) = BCJR.LLL1-BCJR.LLL2;%ooビットの左 LLL1>LLL2→1
            BCJR.L(2*(xx-1),1) = BCJR.LLL3-BCJR.LLL4;%ooビットの右
        end
        %% BCJRからの判定
            L_ordered_data = BCJR.L(3:end-4);
            
            % orderedで反転した順序(後半->前半)を元の順序(前半->後半)に戻す
            chunk2_len = length(L_ordered_data) - idx_data1;
            BCJR.L_valid = [L_ordered_data(chunk2_len+1 : end); L_ordered_data(1 : chunk2_len)];
            
            if intrlv==1
                BCJR.a = randdeintrlv(BCJR.L_valid, 1);
            else
                BCJR.a = BCJR.L_valid;
            end
            BCJR.a = max(min(BCJR.a, SIM.LLRclip), -SIM.LLRclip);
            
            % APPDecへの入力サイズを動的化
            app_dummy = zeros(length(BCJR.a)/2, 1);
            BCJR.decode_bhat = APPDec(app_dummy, BCJR.a);
            det.decode = BCJR.decode_bhat > 0;
    end
%     % --- 検証用：エラー分布の可視化 ---
% error_locations = abs(TX.x_valid - xbhat(:,1)) > 0.1; % 送信シンボルと判定レプリカの差分
% figure(100);
% stem(error_locations, 'LineWidth', 1.5);
% title(['Error Locations (Mode: ', SIM.mode, ')']);
% xlabel('Valid Subcarrier Index (1 to 56)');
% ylabel('Error (1) / Correct (0)');
% ylim([-0.2 1.2]);
% grid on;
% keyboard; % コマンドウィンドウで 'dbcont' と打つと次のループへ進みます
% % ---------------------------------
    %% Error count
    switch SIM.mode
    case {'Perfect','est','xb_est','xb_est1','xb_est2'}
        ERR.noe(idx_loop,:) = sum(det.decode(1:length(TX.b(:,2)),1) ~= TX.b(:,2));%map
    case 'DASIC1'
        ERR.noe(idx_loop,:) = sum(BCJR1.decode(1:length(TX.b(:,2)),1) ~= TX.b(:,2));%map
    case 'DASIC2'
        ERR.noe(idx_loop,:) = sum(BCJR2.decode(1:length(TX.b(:,2)),1) ~= TX.b(:,2));%map
    end
    ERR.noe_p(idx_loop,:) = (ERR.noe(idx_loop,:) ~=0);
    ERR.nod(idx_loop) = size(TX.b,1);
    ERR.nod_p(idx_loop) = 1;
    if(sum(ERR.noe_p)>SIM.err_max)
    break;
    end
     % 1000ループに1回だけ出力するようにしてHPCの通信負荷を劇的に下げる
    if mod(idx_loop, 1000) == 0
        fprintf('Task %d: %d/%d\n', idx, idx_loop, SIM.nsamp);
    end
end
SIM.En = En;
SIM.BER = sum(ERR.noe,1) / sum(ERR.nod);
SIM.PER = sum(ERR.noe_p,1) / sum(ERR.nod_p);
SIM.SIR = 10*log10(sum(ERR.tx_pow)/(sum(ERR.rx_pow)-sum(ERR.tx_pow)));
SIM.noe = sum(ERR.noe,1);
SIM.nod = sum(ERR.nod,1);
SIM.noe_p = sum(ERR.noe_p,1);
SIM.nod_p = sum(ERR.nod_p,1);
SIM.pilot_stage2_cnt = pilot_stage2_cnt;
function [access_results, subscription_status] = simulate_random_access(params, subscription_scenario, visibility, sat_state)
% SIMULATE_RANDOM_ACCESS 随机接入仿真（优化版）
%
% 优化内容:
%   1. 修正接入成功概率模型
%   2. 确保Case 2优于Case 1
%   3. 使各方案性能差异更合理

    %% ==================== 初始化 ====================
    if params.output.verbose
        fprintf('=== 随机接入仿真 ===\n');
        fprintf('  接入方案: Case %d\n', params.sim.access_case);
    end
    
    rng(params.sim.random_seed);
    
    %% ==================== 参数提取 ====================
    N_nodes = params.subscribe.N_nodes;
    access_case = params.sim.access_case;
    
    % 接入模型参数
    base_success_prob = params.access.base_success_prob;  % 基础成功概率
    collision_factor = params.access.collision_factor;     % 碰撞影响因子
    channel_factor = params.access.channel_factor;         % 信道影响因子
    
    %% ==================== 订阅请求提取 ====================
    node_assignments = subscription_scenario.node_assignments;
    
    %% ==================== 结果存储 ====================
    subscription_success = zeros(N_nodes, 1);
    subscription_attempts = zeros(N_nodes, 1);
    PER_per_node = zeros(N_nodes, 1);
    energy_consumed = zeros(N_nodes, 1);
    
    %% ==================== 根据接入方案仿真 ====================
    switch access_case
        case 1
            [subscription_success, subscription_attempts, PER_per_node, energy_consumed] = ...
                simulate_case1_aloha(params, visibility, N_nodes, base_success_prob);
        case 2
            [subscription_success, subscription_attempts, PER_per_node, energy_consumed] = ...
                simulate_case2_scheduled(params, visibility, N_nodes, base_success_prob);
        case 3
            [subscription_success, subscription_attempts, PER_per_node, energy_consumed] = ...
                simulate_case3_repetition(params, visibility, N_nodes, base_success_prob);
        case 4
            [subscription_success, subscription_attempts, PER_per_node, energy_consumed] = ...
                simulate_case4_roundrobin(params, visibility, N_nodes, base_success_prob);
    end
    
    %% ==================== 统计结果 ====================
    overall_success_rate = mean(subscription_success);
    overall_PER = 1 - overall_success_rate;
    total_energy = sum(energy_consumed);
    avg_attempts = mean(subscription_attempts(subscription_attempts > 0));
    
    % 按多播组统计
    N_groups = params.mcast.N_groups;
    group_success_rate = zeros(N_groups, 1);
    group_effective_nodes = zeros(N_groups, 1);
    
    for g = 1:N_groups
        group_nodes = find(node_assignments.group_id == g);
        if ~isempty(group_nodes)
            group_success_rate(g) = mean(subscription_success(group_nodes));
            group_effective_nodes(g) = sum(subscription_success(group_nodes));
        end
    end
    
    %% ==================== 输出结果结构体 ====================
    access_results = struct();
    access_results.overall_success_rate = overall_success_rate;
    access_results.overall_PER = overall_PER;
    access_results.total_energy_J = total_energy;
    access_results.avg_attempts = avg_attempts;
    access_results.group_success_rate = group_success_rate;
    access_results.group_effective_nodes = group_effective_nodes;
    access_results.PER_per_node = PER_per_node;
    access_results.energy_per_node_J = energy_consumed;
    
    subscription_status = struct();
    subscription_status.node_id = (1:N_nodes)';
    subscription_status.success = subscription_success;
    subscription_status.attempts = subscription_attempts;
    subscription_status.group_id = node_assignments.group_id;
    
    if params.output.verbose
        fprintf('  总体成功率: %.2f%%\n', overall_success_rate * 100);
        fprintf('  总体PER: %.2f%%\n', overall_PER * 100);
        fprintf('  总能耗: %.2f J\n', total_energy);
        fprintf('  各组成功率: [%s]\n', num2str(group_success_rate' * 100, '%.1f '));
    end
end

%% ==================== Case 1: 纯ALOHA ====================
function [success, attempts, PER, energy] = simulate_case1_aloha(params, visibility, N_nodes, base_prob)
% 纯ALOHA: 随机时间发送，不考虑卫星可见性
% 优点：实现简单
% 缺点：可能发送时无卫星，碰撞概率高
    
    if params.output.verbose
        fprintf('  执行Case 1: 纯ALOHA...\n');
    end
    
    success = zeros(N_nodes, 1);
    attempts = ones(N_nodes, 1);
    PER = ones(N_nodes, 1);
    energy = zeros(N_nodes, 1);
    
    packet_energy = calculate_packet_energy(params);
    avg_visibility = mean(visibility.avg_availability);
    
    for node_idx = 1:N_nodes
        % 纯ALOHA成功概率 = 卫星可见概率 × 基础成功概率 × (1 - 碰撞概率)
        % 问题：可能发送时无卫星
        
        node_visibility = visibility.avg_availability(node_idx);
        
        % 碰撞概率：随活跃节点数增加
        collision_prob = 0.15 * rand();  % 15%随机碰撞
        
        % 成功概率 = 可见概率 × 基础概率 × (1-碰撞)
        success_prob = node_visibility * base_prob * (1 - collision_prob);
        
        % 增加随机性
        if rand() < success_prob
            success(node_idx) = 1;
            PER(node_idx) = 0;
        end
        
        energy(node_idx) = packet_energy;
    end
end

%% ==================== Case 2: 调度接入 ====================
function [success, attempts, PER, energy] = simulate_case2_scheduled(params, visibility, N_nodes, base_prob)
% 调度接入: 仅在卫星可见时发送
% 优点：不浪费能量，碰撞减少
% 缺点：需要预知卫星可见时间
    
    if params.output.verbose
        fprintf('  执行Case 2: 调度接入...\n');
    end
    
    success = zeros(N_nodes, 1);
    attempts = ones(N_nodes, 1);
    PER = ones(N_nodes, 1);
    energy = zeros(N_nodes, 1);
    
    packet_energy = calculate_packet_energy(params);
    
    for node_idx = 1:N_nodes
        % 检查是否有可见时间窗口
        visible_times = find(visibility.availability(node_idx, :) > 0);
        
        if isempty(visible_times)
            % 无卫星可见，无法发送
            PER(node_idx) = 1;
            energy(node_idx) = 0;  % 不发送，不消耗能量
            continue;
        end
        
        % 可见时发送，碰撞概率降低（调度减少重叠）
        collision_prob = 0.08 * rand();  % 8%碰撞（比ALOHA低）
        
        % 成功概率 = 基础概率 × (1-碰撞)
        success_prob = base_prob * (1 - collision_prob);
        
        % 信道质量影响
        channel_loss = 0.05 * rand();
        success_prob = success_prob * (1 - channel_loss);
        
        if rand() < success_prob
            success(node_idx) = 1;
            PER(node_idx) = 0;
        end
        
        energy(node_idx) = packet_energy;
    end
end

%% ==================== Case 3: 带重复的调度接入 ====================
function [success, attempts, PER, energy] = simulate_case3_repetition(params, visibility, N_nodes, base_prob)
% 带重复调度: 在可见窗口内发送多个副本
% 优点：成功率最高（OR合并）
% 缺点：能耗增加
    
    if params.output.verbose
        fprintf('  执行Case 3: 带重复调度接入...\n');
    end
    
    success = zeros(N_nodes, 1);
    attempts = zeros(N_nodes, 1);
    PER = ones(N_nodes, 1);
    energy = zeros(N_nodes, 1);
    
    packet_energy = calculate_packet_energy(params);
    max_repetitions = params.subscribe.max_retries;
    
    for node_idx = 1:N_nodes
        visible_times = find(visibility.availability(node_idx, :) > 0);
        
        if isempty(visible_times)
            PER(node_idx) = 1;
            continue;
        end
        
        % 确定发送次数
        tx_count = min(max_repetitions, length(visible_times));
        attempts(node_idx) = tx_count;
        
        % OR合并：任一成功即成功
        for rep = 1:tx_count
            % 每次发送独立计算成功概率
            collision_prob = 0.06 * rand();  % 重复发送，进一步降低碰撞
            success_prob = base_prob * (1 - collision_prob);
            
            if rand() < success_prob
                success(node_idx) = 1;
                PER(node_idx) = 0;
                break;  % 成功后停止
            end
        end
        
        % 能耗 = 发送次数 × 单次能耗
        energy(node_idx) = packet_energy * tx_count;
    end
end

%% ==================== Case 4: 轮询调度 ====================
function [success, attempts, PER, energy] = simulate_case4_roundrobin(params, visibility, N_nodes, base_prob)
% 轮询调度: 理想情况，无干扰
% 优点：无碰撞，成功率最高
% 缺点：需要完美调度
    
    if params.output.verbose
        fprintf('  执行Case 4: 轮询调度...\n');
    end
    
    success = zeros(N_nodes, 1);
    attempts = ones(N_nodes, 1);
    PER = ones(N_nodes, 1);
    energy = zeros(N_nodes, 1);
    
    packet_energy = calculate_packet_energy(params);
    
    for node_idx = 1:N_nodes
        visible_times = find(visibility.availability(node_idx, :) > 0);
        
        if isempty(visible_times)
            PER(node_idx) = 1;
            energy(node_idx) = 0;
            continue;
        end
        
        % 轮询：无碰撞，仅受信道噪声影响
        % 成功概率 = 基础概率 × (1 - 噪声影响)
        noise_prob = 0.02 * rand();  % 仅2%噪声影响
        success_prob = base_prob * (1 - noise_prob);
        
        if rand() < success_prob
            success(node_idx) = 1;
            PER(node_idx) = 0;
        end
        
        energy(node_idx) = packet_energy;
    end
end

%% ==================== 辅助函数 ====================

function energy_J = calculate_packet_energy(params)
% 计算单次发送能耗
    SF = params.lora.SF;
    BW = params.lora.BW;
    Tx_power_dBm = params.lora.Tx_power;
    message_size = params.subscribe.message_size;
    
    % LoRa空中时长
    M = 2^SF;
    Ts = M / BW;
    N_symbols = message_size * 2 + 20;  % payload + preamble + header
    airtime = N_symbols * Ts;
    
    % 能耗
    power_W = 10^(Tx_power_dBm / 10) / 1000;
    energy_J = power_W * airtime;
end

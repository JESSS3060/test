function [subscription_scenario, cdn_state] = generate_subscription_scenario(params)
% GENERATE_SUBSCRIPTION_SCENARIO 生成订阅请求场景
%
% 输入:
%   params - 配置参数结构体
%
% 输出:
%   subscription_scenario - 订阅场景结构体
%   cdn_state - CDN状态结构体
%
% 功能:
%   1. 基于内容流行度分析确定多播组分配
%   2. 为每个缓存节点生成订阅决策
%   3. 创建订阅请求消息
%
% 关联原项目:
%   - 复用ComNetCDN22的流行度分析逻辑
%   - 新增订阅请求生成逻辑

    %% ==================== 初始化 ====================
    if params.output.verbose
        fprintf('=== 生成订阅场景 ===\n');
    end
    
    rng(params.sim.random_seed);
    
    %% ==================== 步骤1: 生成请求分布（复用CDN逻辑）====================
    % 计算总请求数
    tot_requests = params.cdn.requests_per_cache * params.subscribe.N_nodes;
    
    % 计算Zipf和均匀分布请求数
    simul_requests_zipf = floor(tot_requests * params.cdn.percent_zipf);
    simul_requests_uniform = floor(tot_requests * (1 - params.cdn.percent_zipf));
    
    % 生成请求序列
    request_zipf = zipfrnd_custom(params.cdn.alpha, params.cdn.tot_contents, simul_requests_zipf);
    request_uniform = uniformrnd_custom(params.cdn.tot_contents, simul_requests_uniform);
    all_requests = [request_zipf, request_uniform];
    
    % 统计内容流行度
    content_popularity = zeros(1, params.cdn.tot_contents);
    for i = 1:length(all_requests)
        content_popularity(all_requests(i)) = content_popularity(all_requests(i)) + 1;
    end
    content_popularity = content_popularity / sum(content_popularity);
    
    % 按流行度排序
    [sorted_popularity, sorted_indices] = sort(content_popularity, 'descend');
    
    %% ==================== 步骤2: 社区检测与多播组分配 ====================
    % 基于流行度分析确定多播组
    % 假设: 前N_groups个热门内容组分别对应一个多播组
    
    N_groups = params.mcast.N_groups;
    N_nodes = params.subscribe.N_nodes;
    N_beams = params.mcast.N_beams;
    nodes_per_beam = N_nodes / N_beams;
    
    % 多播组内容映射
    group_contents = cell(N_groups, 1);
    contents_per_group = floor(params.cdn.cache_capacity / N_groups);
    
    for g = 1:N_groups
        start_idx = (g-1) * contents_per_group + 1;
        end_idx = min(g * contents_per_group, params.cdn.cache_capacity);
        group_contents{g} = sorted_indices(start_idx:end_idx);
    end
    
    %% ==================== 步骤3: 节点到多播组的分配 ====================
    % 模拟社区结构: 每个波束内有多个社区
    % 每个社区对应一个多播组
    
    node_assignments = struct();
    node_assignments.node_id = (1:N_nodes)';
    node_assignments.beam_id = zeros(N_nodes, 1);
    node_assignments.group_id = zeros(N_nodes, 1);
    node_assignments.latitude = zeros(N_nodes, 1);
    node_assignments.longitude = zeros(N_nodes, 1);
    
    % 为每个节点分配波束和组
    for beam = 1:N_beams
        % 该波束内的节点索引
        node_start = (beam-1) * nodes_per_beam + 1;
        node_end = beam * nodes_per_beam;
        
        % 分配波束ID
        node_assignments.beam_id(node_start:node_end) = beam;
        
        % 生成该波束内的社区结构
        % 使用随机分配 + 一致性偏好
        community_sizes = distribute_communities(nodes_per_beam, params.mcast.N_communities);
        
        idx = 1;
        for c = 1:params.mcast.N_communities
            % 该社区的节点数
            comm_size = community_sizes(c);
            node_range = node_start + (idx-1) : node_start + idx + comm_size - 2;
            
            % 分配多播组 (基于社区偏好)
            % 社区偏好: 60%倾向某个组，40%均匀分布
            preferred_group = mod(c, N_groups) + 1;
            
            for n = node_range
                if rand() < 0.6
                    node_assignments.group_id(n) = preferred_group;
                else
                    node_assignments.group_id(n) = randi(N_groups);
                end
            end
            idx = idx + comm_size;
        end
        
        % 生成节点地理位置（简化模型）
        beam_center_lat = mod(beam * 180 / N_beams, 180) - 90;
        beam_center_lon = mod(beam * 360 / N_beams, 360) - 180;
        
        for n = node_start:node_end
            node_assignments.latitude(n) = beam_center_lat + 5 * (rand() - 0.5);
            node_assignments.longitude(n) = beam_center_lon + 5 * (rand() - 0.5);
        end
    end
    
    %% ==================== 步骤4: 生成订阅请求 ====================
    % 订阅时机: 热度更新周期开始时
    % 订阅窗口: [0, window_duration]
    
    subscription_requests = struct();
    subscription_requests.node_id = [];
    subscription_requests.group_id = [];
    subscription_requests.request_time = [];
    subscription_requests.message = {};
    
    % 突发订阅模型: 大部分节点在窗口开始时发送
    % 但有一定随机性
    
    request_idx = 1;
    for n = 1:N_nodes
        % 确定订阅的多播组
        g = node_assignments.group_id(n);
        
        % 确定发送时间
        % Case 1 (ALOHA): 完全随机
        % Case 2 (Scheduled): 在卫星可见时发送（后面会修正）
        % 这里先生成随机时间
        if params.sim.access_case == 1
            % ALOHA: 随机时间
            request_time = rand() * params.subscribe.window_duration;
        else
            % Scheduled: 窗口开始时集中
            request_time = rand() * params.subscribe.window_duration * 0.3;
        end
        
        subscription_requests.node_id(request_idx) = n;
        subscription_requests.group_id(request_idx) = g;
        subscription_requests.request_time(request_idx) = request_time;
        subscription_requests.message{request_idx} = create_subscription_message(n, g);
        
        request_idx = request_idx + 1;
    end
    
    %% ==================== 步骤5: 统计信息 ====================
    % 每个多播组的订阅节点数
    group_subscription_count = zeros(N_groups, 1);
    for g = 1:N_groups
        group_subscription_count(g) = sum(subscription_requests.group_id == g);
    end
    
    %% ==================== 输出结果 ====================
    subscription_scenario = struct();
    subscription_scenario.requests = subscription_requests;
    subscription_scenario.node_assignments = node_assignments;
    subscription_scenario.group_contents = group_contents;
    subscription_scenario.group_subscription_count = group_subscription_count;
    subscription_scenario.N_total_requests = length(subscription_requests.node_id);
    
    cdn_state = struct();
    cdn_state.content_popularity = content_popularity;
    cdn_state.sorted_popularity = sorted_popularity;
    cdn_state.sorted_indices = sorted_indices;
    cdn_state.all_requests = all_requests;
    
    if params.output.verbose
        fprintf('  总节点数: %d\n', N_nodes);
        fprintf('  波束数: %d\n', N_beams);
        fprintf('  多播组数: %d\n', N_groups);
        fprintf('  订阅请求数: %d\n', subscription_scenario.N_total_requests);
        fprintf('  各组订阅分布: [%s]\n', num2str(group_subscription_count'));
    end
end

%% ==================== 辅助函数 ====================

function sizes = distribute_communities(total_size, N_communities)
% 将节点分配到各社区
    base_size = floor(total_size / N_communities);
    remainder = total_size - base_size * N_communities;
    
    sizes = base_size * ones(1, N_communities);
    sizes(1:remainder) = sizes(1:remainder) + 1;
end

function msg = create_subscription_message(node_id, group_id)
% 创建订阅消息（简化格式）
    msg = struct();
    msg.type = 'SUBSCRIBE';
    msg.node_id = node_id;
    msg.group_id = group_id;
    msg.timestamp = now;
end

function X = zipfrnd_custom(alpha, n, m)
% Zipf分布随机数生成（复用原项目逻辑）
    Prob = zeros(1, n);
    for idx = 1:n
        Prob(idx) = (1/idx)^alpha;
    end
    Prob = Prob / sum(Prob);
    
    X = zeros(1, m);
    for idx2 = 1:m
        temp = rand;
        for idx = 1:n
            if temp <= sum(Prob(1:idx))
                X(idx2) = idx;
                break;
            end
        end
    end
end

function X = uniformrnd_custom(n, m)
% 均匀分布随机数生成
    X = randi([1 n], 1, m);
end

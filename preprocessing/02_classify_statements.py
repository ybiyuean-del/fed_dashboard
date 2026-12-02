"""
classify.py
目的: 用 gtfintechlab/FOMC-RoBERTa 模型对FOMC声明进行鹰鸽分类
输入: data/fomc_statements.csv
输出: data/fomc_scores.csv

安装依赖:
    pip install transformers torch pandas tqdm

模型来源:
    https://github.com/gtfintechlab/fomc-hawkish-dovish
    论文: "From Words to Hawkishness" (Shah et al., 2023)

模型标签:
    0 = Dovish  (鸽派, 倾向宽松)
    1 = Hawkish (鹰派, 倾向收紧)
    2 = Neutral (中性)
"""

import pandas as pd
import numpy as np
import torch
from transformers import AutoTokenizer, AutoModelForSequenceClassification
from tqdm import tqdm
import re
import os

# =============================================================================
# 配置
# =============================================================================
MODEL_NAME = "gtfintechlab/FOMC-RoBERTa"
MODEL_REVISION = "1c0e40cc6f364fe60f92482ffa496f65647f4a34"
INPUT_FILE  = "data/fomc_statements.csv"
OUTPUT_FILE = "data/fomc_scores.csv"
DETAIL_FILE = "data/fomc_sentence_detail.csv"  # 可选: 每句话的分类结果

LABELS = {0: "dovish", 1: "hawkish", 2: "neutral"}
torch.set_num_threads(min(4, os.cpu_count() or 1))
BATCH_SIZE = 16   # 根据你的内存调整, GPU可以调大
MAX_LENGTH = 512  # RoBERTa最大token数

# =============================================================================
# 加载模型
# =============================================================================
print(f"Loading model: {MODEL_NAME}")
print("(首次运行会下载模型文件, 约1.4GB, 请耐心等待)\n")

tokenizer = AutoTokenizer.from_pretrained(MODEL_NAME, revision=MODEL_REVISION)
model = AutoModelForSequenceClassification.from_pretrained(MODEL_NAME, revision=MODEL_REVISION)
model.eval()

# 如果有GPU就用GPU
device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
model = model.to(device)
print(f"Using device: {device}\n")

# =============================================================================
# 文本预处理: 把一个event的文本分割成句子
# =============================================================================
def split_into_sentences(text):
    """
    简单的句子分割:
    - 按句号/感叹号/问号分割
    - 过滤掉太短的片段 (< 20字符)
    - 去掉首尾空白
    """
    if not isinstance(text, str) or len(text) < 50:
        return []
    
    # 在这些标点后面分割, 但保留缩写(Mr. Dr. U.S.等)
    sentences = re.split(r'(?<=[.!?])\s+(?=[A-Z])', text)
    
    # 清洗
    sentences = [s.strip() for s in sentences]
    sentences = [s for s in sentences if len(s) > 20]
    
    return sentences

# =============================================================================
# 批量分类函数
# =============================================================================
def classify_sentences_batch(sentences):
    """
    对一批句子进行分类, 返回每句话的标签和概率
    """
    if not sentences:
        return []
    
    # Tokenize
    inputs = tokenizer(
        sentences,
        return_tensors="pt",
        truncation=True,
        padding=True,
        max_length=MAX_LENGTH
    )
    inputs = {k: v.to(device) for k, v in inputs.items()}
    
    with torch.no_grad():
        outputs = model(**inputs)
    
    probs = torch.softmax(outputs.logits, dim=1).cpu().numpy()
    labels_idx = np.argmax(probs, axis=1)
    
    results = []
    for i, sent in enumerate(sentences):
        results.append({
            "sentence":     sent,
            "label":        LABELS[labels_idx[i]],
            "prob_dovish":  round(float(probs[i][0]), 4),
            "prob_hawkish": round(float(probs[i][1]), 4),
            "prob_neutral": round(float(probs[i][2]), 4),
        })
    
    return results

# =============================================================================
# 计算event-level鹰鸽评分
# 公式: score = (n_hawkish - n_dovish) / n_total
# 范围: -1 (全鸽) 到 +1 (全鹰)
# =============================================================================
def compute_event_score(sentence_results):
    """
    把一个event的句子级别结果聚合成一个分数
    """
    if not sentence_results:
        return {
            "hawk_dove_score": None,
            "n_sentences":     0,
            "n_hawkish":       0,
            "n_dovish":        0,
            "n_neutral":       0,
            "pct_hawkish":     None,
            "pct_dovish":      None,
        }
    
    n_hawkish = sum(1 for r in sentence_results if r["label"] == "hawkish")
    n_dovish  = sum(1 for r in sentence_results if r["label"] == "dovish")
    n_neutral = sum(1 for r in sentence_results if r["label"] == "neutral")
    n_total   = len(sentence_results)
    
    score = (n_hawkish - n_dovish) / n_total
    
    return {
        "hawk_dove_score": round(score, 4),
        "n_sentences":     n_total,
        "n_hawkish":       n_hawkish,
        "n_dovish":        n_dovish,
        "n_neutral":       n_neutral,
        "pct_hawkish":     round(n_hawkish / n_total * 100, 1),
        "pct_dovish":      round(n_dovish  / n_total * 100, 1),
    }

# =============================================================================
# 主程序
# =============================================================================
print(f"Reading: {INPUT_FILE}")
df = pd.read_csv(INPUT_FILE)
print(f"Found {len(df)} events\n")

event_scores   = []
all_sentences  = []   # 保存所有句子的详细结果 (可选)

for _, row in tqdm(df.iterrows(), total=len(df), desc="Classifying"):
    
    # 分句
    sentences = split_into_sentences(row["text"])
    
    if not sentences:
        print(f"  Warning: No sentences for {row['date']}, skipping")
        continue
    
    # 批量分类 (按batch处理, 避免OOM)
    all_results = []
    for i in range(0, len(sentences), BATCH_SIZE):
        batch = sentences[i:i + BATCH_SIZE]
        batch_results = classify_sentences_batch(batch)
        all_results.extend(batch_results)
    
    # event-level聚合
    score_dict = compute_event_score(all_results)
    score_dict.update({
        "date":       row["date"],
        "event_type": row.get("event_type", "statement"),
        "speaker":    row.get("speaker", "FOMC"),
    })
    event_scores.append(score_dict)
    
    # 保存句子级别详情 (可选)
    for res in all_results:
        res["date"]       = row["date"]
        res["event_type"] = row.get("event_type", "statement")
        all_sentences.append(res)

# =============================================================================
# 保存结果
# =============================================================================
scores_df = pd.DataFrame(event_scores)

# 重排列顺序
col_order = ["date", "event_type", "speaker", "hawk_dove_score",
             "n_sentences", "n_hawkish", "n_dovish", "n_neutral",
             "pct_hawkish", "pct_dovish"]
scores_df = scores_df[[c for c in col_order if c in scores_df.columns]]
scores_df = scores_df.sort_values("date").reset_index(drop=True)

scores_df.to_csv(OUTPUT_FILE, index=False)
print(f"\n保存event-level分数: {OUTPUT_FILE}")

# 句子详情 (可选)
if all_sentences:
    sent_df = pd.DataFrame(all_sentences)
    sent_df.to_csv(DETAIL_FILE, index=False)
    print(f"保存句子详情: {DETAIL_FILE}")

# =============================================================================
# 简单统计
# =============================================================================
print("\n=== 分类结果统计 ===")
print(scores_df.describe())
print(f"\n最鹰派的5次event:")
print(scores_df.nlargest(5, "hawk_dove_score")[["date", "hawk_dove_score", "pct_hawkish", "pct_dovish"]])
print(f"\n最鸽派的5次event:")
print(scores_df.nsmallest(5, "hawk_dove_score")[["date", "hawk_dove_score", "pct_hawkish", "pct_dovish"]])

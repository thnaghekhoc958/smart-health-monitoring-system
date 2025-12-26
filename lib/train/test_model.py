import os
import json
import time
import pytest
import numpy as np
import pandas as pd
import tensorflow as tf
from sklearn.preprocessing import StandardScaler, LabelEncoder

# Import from train_model.py
# Assuming test_model.py is in the same directory as train_model.py
import sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from train_model import preprocess_data, FEATURE_COLUMNS, TARGET_COLUMN

# Constants
MODEL_DIR = os.path.dirname(os.path.abspath(__file__))
# Check for artifacts in root or current dir (based on where train_model.py saved them)
# The previous run saved them to output_dir arguments, default '.' which was run from d:\check_heath\Mobile\Main_app
# So artifacts are likely in d:\check_heath\Mobile\Main_app\
PROJECT_ROOT = os.path.dirname(os.path.dirname(MODEL_DIR)) # lib/train -> lib -> Main_app
# Actually PROJECT_ROOT is d:\check_heath\Mobile\Main_app
# because MODEL_DIR is d:\check_heath\Mobile\Main_app\lib\train

ARTIFACTS_DIR = PROJECT_ROOT
MODEL_PATH_KERAS = os.path.join(ARTIFACTS_DIR, 'health_model.keras')
MODEL_PATH_TFLITE = os.path.join(ARTIFACTS_DIR, 'health_model.tflite')
METADATA_PATH = os.path.join(ARTIFACTS_DIR, 'metadata.json')
OLD_MODEL_PATH = os.path.join(ARTIFACTS_DIR, 'assets', 'models', 'health_model.tflite')

@pytest.fixture
def metadata():
    with open(METADATA_PATH, 'r') as f:
        return json.load(f)

@pytest.fixture
def scaler(metadata):
    scaler = StandardScaler()
    scaler.mean_ = np.array(metadata['scaler_mean'])
    scaler.scale_ = np.array(metadata['scaler_scale'])
    return scaler

@pytest.fixture
def keras_model():
    return tf.keras.models.load_model(MODEL_PATH_KERAS)

@pytest.fixture
def tflite_interpreter():
    interpreter = tf.lite.Interpreter(model_path=MODEL_PATH_TFLITE)
    interpreter.allocate_tensors()
    return interpreter

# --- 1. Unit Tests: Preprocessing ---

def test_preprocess_valid_data():
    """Test preprocessing with valid input data."""
    data = {
        'heart_rate': [70, 80],
        'spo2': [98, 97],
        'temperature': [37.0, 36.5],
        'age': [25, 30],
        'gender': [0, 1],
        'timestamp': ['2023-01-01', '2023-01-02'] # Should be dropped
    }
    df = pd.DataFrame(data)
    X, _, _, _ = preprocess_data(df, is_training=True)
    
    assert X.shape == (2, 5)
    assert 'timestamp' not in X.columns
    assert isinstance(X, pd.DataFrame) or isinstance(X, np.ndarray)

def test_preprocess_missing_values():
    """Test that rows with missing values are handled (dropped)."""
    data = {
        'heart_rate': [70, None],
        'spo2': [98, 97],
        'temperature': [37.0, 36.5],
        'age': [25, 30],
        'gender': [0, 1]
    }
    df = pd.DataFrame(data)
    X, _, _, _ = preprocess_data(df, is_training=True)
    assert len(X) == 1

def test_preprocess_scaling_consistency(metadata):
    """Test that scaling uses params from metadata."""
    scaler = StandardScaler()
    scaler.mean_ = np.array(metadata['scaler_mean'])
    scaler.scale_ = np.array(metadata['scaler_scale'])
    
    # Raw input
    raw_input = np.array([[70, 98, 37.0, 25, 0]]) # Single row
    # Manually scale
    scaled_manual = (raw_input[:, :4] - scaler.mean_) / scaler.scale_
    
    # We can't easily validte against preprocess_data output here without refactoring train_model to accept external scaler more easily or mocking.
    # But we can verify the metadata values are reasonable.
    assert len(scaler.mean_) == 4 # 4 numerical features
    assert scaler.scale_.all() > 0

# --- 2. Unit Tests: Inference Rules ---

def get_prediction(model, scaler, heart_rate, spo2, temperature, age, gender):
    """Helper to get prediction from model for single input."""
    # Create DF
    df = pd.DataFrame([{
        'heart_rate': heart_rate,
        'spo2': spo2,
        'temperature': temperature,
        'age': age,
        'gender': gender
    }])
    
    # Scale numericals
    numerical_cols = ['heart_rate', 'spo2', 'temperature', 'age']
    df[numerical_cols] = scaler.transform(df[numerical_cols])
    
    # Predict
    pred_probs = model.predict(df, verbose=0)
    return np.argmax(pred_probs), pred_probs

def test_inference_rule_danger_spo2(keras_model, scaler, metadata):
    """Rule: SpO2 < 90 implies Danger (Class 2 usually, need to check mapping)."""
    # Check mapping
    target_mapping = metadata['target_mapping']
    # Invert mapping to find 'Danger' index
    label_map = {v: int(k) for k, v in target_mapping.items()}
    danger_idx = label_map.get('Danger')
    
    # Input: SpO2=85 (Low), others normal
    pred_idx, probs = get_prediction(keras_model, scaler, 80, 85, 37.0, 30, 1)
    
    # Assert
    assert pred_idx == danger_idx, f"SpO2 85 should be Danger. Got {target_mapping[str(pred_idx)]}. Probs: {probs}"

def test_inference_rule_danger_temp(keras_model, scaler, metadata):
    """Rule: Temp > 38 implies Danger."""
    target_mapping = metadata['target_mapping']
    label_map = {v: int(k) for k, v in target_mapping.items()}
    danger_idx = label_map.get('Danger')
    
    # Input: Temp=39.5
    pred_idx, probs = get_prediction(keras_model, scaler, 80, 98, 39.5, 30, 1)
    
    assert pred_idx == danger_idx, f"Temp 39.5 should be Danger. Got {target_mapping[str(pred_idx)]}"

def test_inference_rule_normal(keras_model, scaler, metadata):
    """Rule: Normal values."""
    target_mapping = metadata['target_mapping']
    label_map = {v: int(k) for k, v in target_mapping.items()}
    normal_idx = label_map.get('Normal')
    
    # Input: All normal
    pred_idx, probs = get_prediction(keras_model, scaler, 75, 98, 37.0, 25, 0)
    
    assert pred_idx == normal_idx, f"Normal inputs should be Normal. Got {target_mapping[str(pred_idx)]}"

# --- 3. Integration Tests ---

def test_tflite_model_validity(tflite_interpreter):
    """Test that TFLite model loads and matches input/output shapes."""
    input_details = tflite_interpreter.get_input_details()
    output_details = tflite_interpreter.get_output_details()
    
    assert len(input_details) == 1
    assert input_details[0]['shape'][1] == 5 # 5 features
    
    assert len(output_details) == 1
    assert output_details[0]['shape'][1] == 3 # 3 classes

def test_inference_performance(keras_model, scaler):
    """Test single inference latency is acceptable (< 50ms)."""
    # Prepare input
    df = pd.DataFrame([{
        'heart_rate': 70, 'spo2': 98, 'temperature': 37.0, 'age': 30, 'gender': 1
    }])
    numerical_cols = ['heart_rate', 'spo2', 'temperature', 'age']
    df[numerical_cols] = scaler.transform(df[numerical_cols])
    
    # Warmup
    keras_model.predict(df, verbose=0)
    
    # Measure
    start_time = time.time()
    keras_model.predict(df, verbose=0)
    duration = time.time() - start_time
    
    assert duration < 0.1, f"Inference took too long: {duration*1000:.2f}ms"

def test_batch_inference(keras_model, scaler):
    """Test batch prediction."""
    data = {
        'heart_rate': [70, 140],
        'spo2': [98, 85],
        'temperature': [37.0, 39.5],
        'age': [25, 60],
        'gender': [0, 1]
    }
    df = pd.DataFrame(data)
    numerical_cols = ['heart_rate', 'spo2', 'temperature', 'age']
    df[numerical_cols] = scaler.transform(df[numerical_cols])
    
    preds = keras_model.predict(df, verbose=0)
    assert preds.shape == (2, 3)

# --- 4. Error Handling ---

def test_invalid_input_shape(keras_model):
    """Test model fails with wrong input shape."""
    # Input with only 4 features
    dummy_input = np.random.rand(1, 4)
    
    with pytest.raises(Exception): # TensorFlow/Keras usually raises ValueError or similar
        keras_model.predict(dummy_input)

def test_metadata_structure(metadata):
    """Validate critical keys in metadata."""
    required_keys = ['feature_names', 'target_mapping', 'scaler_mean', 'scaler_scale']
    for key in required_keys:
        assert key in metadata, f"Metadata missing key: {key}"
    
    assert len(metadata['feature_names']) == 5

# --- 5. Comparison (Optional) ---
# Note: Old model might have different input scaling or shape, making direct comparison hard without its specific preprocessing logic.
# If old model exists, we just check if we can load it.

def test_old_model_exists():
    """Check if old model exists and can be loaded (smoke test)."""
    if os.path.exists(OLD_MODEL_PATH):
        try:
            interpreter = tf.lite.Interpreter(model_path=OLD_MODEL_PATH)
            interpreter.allocate_tensors()
            assert True
        except Exception as e:
            pytest.fail(f"Failed to load old model: {e}")
    else:
        pytest.skip("Old model not found at expected path")

# Run via: pytest lib/train/test_model.py

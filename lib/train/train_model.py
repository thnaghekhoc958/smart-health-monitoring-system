import argparse
import json
import logging
import os
import sys
from datetime import datetime
import joblib
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import seaborn as sns
import tensorflow as tf
from sklearn.model_selection import StratifiedKFold, train_test_split
from sklearn.preprocessing import LabelEncoder, StandardScaler
from sklearn.utils.class_weight import compute_class_weight
from sklearn.metrics import classification_report, confusion_matrix

# Configure Logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.StreamHandler(sys.stdout),
        logging.FileHandler('training.log')
    ]
)
logger = logging.getLogger(__name__)

# Constants
DEFAULT_DATA_PATH = 'health_data.csv'
MODEL_DIR = os.path.dirname(os.path.abspath(__file__))
if not os.path.exists(MODEL_DIR):
    os.makedirs(MODEL_DIR)

TARGET_COLUMN = 'label'
FEATURE_COLUMNS = ['heart_rate', 'spo2', 'temperature', 'age', 'gender']
TIMESTAMP_COLUMN = 'timestamp'

def load_data(file_path):
    """Loads dataset from CSV file."""
    if not os.path.exists(file_path):
        # Try looking in parent directory if not found in current/train
        parent_path = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(file_path))), os.path.basename(file_path)) 
        # Actually user said data is at root: d:\check_heath\Mobile\Main_app\health_data.csv
        # And script is in lib/train
        # So we check input path, then try generic locations
        if os.path.exists(os.path.join('..', '..', file_path)):
             file_path = os.path.join('..', '..', file_path)
        elif os.path.exists(os.path.join(MODEL_DIR, file_path)):
             file_path = os.path.join(MODEL_DIR, file_path)
             
    if not os.path.exists(file_path):
        logger.error(f"File not found: {file_path}")
        raise FileNotFoundError(f"File not found: {file_path}")
        
    logger.info(f"Loading data from {file_path}...")
    try:
        df = pd.read_csv(file_path)
        logger.info(f"Data loaded successfully. Shape: {df.shape}")
        return df
    except Exception as e:
        logger.error(f"Error loading data: {e}")
        raise

def preprocess_data(df, is_training=True, scaler=None, le=None):
    """
    Preprocesses the data:
    - Drops timestamp
    - Encodes target label
    - Normalizes numerical features
    """
    logger.info("Preprocessing data...")
    
    # 1. Drop timestamp if exists
    if TIMESTAMP_COLUMN in df.columns:
        df = df.drop(columns=[TIMESTAMP_COLUMN])
    
    # 2. Check for missing values
    if df.isnull().any().any():
        logger.warning("Missing values found. Dropping rows with missing values.")
        df = df.dropna()

    # 3. Separate features and target
    X = df[FEATURE_COLUMNS]
    y = df[TARGET_COLUMN] if TARGET_COLUMN in df.columns else None
    
    # 4. Input validation (Simple check)
    if not all(col in X.columns for col in FEATURE_COLUMNS):
        raise ValueError(f"Missing feature columns. Required: {FEATURE_COLUMNS}")

    # 5. Label Encoding
    if y is not None:
        if is_training:
            le = LabelEncoder()
            y_encoded = le.fit_transform(y)
        else:
            if le is None:
                raise ValueError("LabelEncoder must be provided for inference.")
            y_encoded = le.transform(y)
    else:
        y_encoded = None

    # 6. Scaling
    numerical_cols = ['heart_rate', 'spo2', 'temperature', 'age']
    
    if is_training:
        scaler = StandardScaler()
        X[numerical_cols] = scaler.fit_transform(X[numerical_cols])
    else:
        if scaler is None:
            raise ValueError("Scaler must be provided for inference.")
        X[numerical_cols] = scaler.transform(X[numerical_cols])
        
    logger.info("Preprocessing completed.")
    return X, y_encoded, scaler, le

def build_model(input_shape, num_classes):
    """Builds a simple Feed-Forward Neural Network."""
    model = tf.keras.Sequential([
        tf.keras.layers.Dense(32, activation='relu', input_shape=(input_shape,)),
        tf.keras.layers.Dropout(0.2),
        tf.keras.layers.Dense(16, activation='relu'),
        tf.keras.layers.Dense(num_classes, activation='softmax')
    ])
    
    model.compile(
        optimizer='adam',
        loss='sparse_categorical_crossentropy',
        metrics=['accuracy']
    )
    return model

def train(data_path, epochs, batch_size, output_dir, use_class_weights=True):
    """Main training loop."""
    
    # Load and Preprocess
    df = load_data(data_path)
    X, y, scaler, le = preprocess_data(df, is_training=True)
    
    # Save Metadata
    metadata = {
        'feature_names': FEATURE_COLUMNS,
        'target_mapping': {str(i): label for i, label in enumerate(le.classes_)},
        'scaler_mean': scaler.mean_.tolist(),
        'scaler_scale': scaler.scale_.tolist(),
        'training_timestamp': datetime.now().isoformat()
    }
    
    metadata_path = os.path.join(output_dir, 'metadata.json')
    with open(metadata_path, 'w') as f:
        json.dump(metadata, f, indent=4)
    logger.info(f"Metadata saved to {metadata_path}")
    
    # Class Weights
    class_weights = None
    if use_class_weights:
        weights = compute_class_weight(
            class_weight='balanced',
            classes=np.unique(y),
            y=y
        )
        class_weights = dict(enumerate(weights))
        logger.info(f"Class weights computed: {class_weights}")

    # Split Data (Stratified)
    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, stratify=y, random_state=42
    )
    
    # Model Setup
    model = build_model(input_shape=X_train.shape[1], num_classes=len(le.classes_))
    model.summary(print_fn=logger.info)
    
    # Callbacks
    callbacks = [
        tf.keras.callbacks.EarlyStopping(
            monitor='val_loss', patience=10, restore_best_weights=True, verbose=1
        ),
        tf.keras.callbacks.ModelCheckpoint(
            filepath=os.path.join(output_dir, 'best_model.h5'),
            monitor='val_loss', save_best_only=True, verbose=1
        ),
        tf.keras.callbacks.ReduceLROnPlateau(
            monitor='val_loss', factor=0.5, patience=5, min_lr=1e-6, verbose=1
        )
    ]
    
    # Training
    logger.info("Starting training...")
    history = model.fit(
        X_train, y_train,
        validation_split=0.1,  # 10% of training data for validation
        epochs=epochs,
        batch_size=batch_size,
        callbacks=callbacks,
        class_weight=class_weights,
        verbose=1
    )
    
    # Evaluation
    logger.info("Evaluating model...")
    loss, accuracy = model.evaluate(X_test, y_test, verbose=0)
    logger.info(f"Test Loss: {loss:.4f}, Test Accuracy: {accuracy:.4f}")
    
    y_pred_probs = model.predict(X_test)
    y_pred = np.argmax(y_pred_probs, axis=1)
    
    report = classification_report(y_test, y_pred, target_names=le.classes_)
    logger.info("\nClassification Report:\n" + report)
    
    # Confusion Matrix
    cm = confusion_matrix(y_test, y_pred)
    plt.figure(figsize=(8, 6))
    sns.heatmap(cm, annot=True, fmt='d', cmap='Blues', 
                xticklabels=le.classes_, yticklabels=le.classes_)
    plt.title('Confusion Matrix')
    plt.ylabel('True Label')
    plt.xlabel('Predicted Label')
    plt.tight_layout()
    cm_path = os.path.join(output_dir, 'confusion_matrix.png')
    plt.savefig(cm_path)
    logger.info(f"Confusion matrix saved to {cm_path}")
    
    # Save Model (Keras)
    model_path = os.path.join(output_dir, 'health_model.keras')
    model.save(model_path)
    logger.info(f"Keras model saved to {model_path}")

    # Convert to TFLite
    logger.info("Converting to TFLite...")
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    tflite_model = converter.convert()
    
    tflite_path = os.path.join(output_dir, 'health_model.tflite')
    with open(tflite_path, 'wb') as f:
        f.write(tflite_model)
    logger.info(f"TFLite model saved to {tflite_path}")

def run_tests():
    """Runs basic unit tests for preprocessing."""
    logger.info("Running unit tests...")
    
    # Mock Data
    data = {
        'heart_rate': [60, 100, 150],
        'spo2': [98, 95, 85],
        'temperature': [36.5, 37.5, 39.0],
        'age': [30, 45, 60],
        'gender': [0, 1, 0],
        'label': ['Normal', 'NeedRest', 'Danger'],
        'timestamp': ['2023-01-01', '2023-01-02', '2023-01-03']
    }
    df = pd.DataFrame(data)
    
    try:
        X, y, scaler, le = preprocess_data(df, is_training=True)
        
        # Assertions
        assert X.shape == (3, 5), f"Result shape mismatch: {X.shape}"
        assert 'timestamp' not in X.columns, "Timestamp should be removed"
        assert len(le.classes_) == 3, "Should have 3 classes"
        assert np.isclose(X['heart_rate'].mean(), 0, atol=1e-1), "Scaling failed (mean != 0)"
        
        logger.info("All tests passed!")
        return True
    except Exception as e:
        logger.error(f"Tests failed: {e}")
        return False

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description="Train Health Classification Model")
    parser.add_argument('--data', type=str, default=DEFAULT_DATA_PATH, help='Path to CSV data file')
    parser.add_argument('--epochs', type=int, default=50, help='Number of training epochs')
    parser.add_argument('--batch_size', type=int, default=32, help='Batch size')
    parser.add_argument('--output_dir', type=str, default='.', help='Directory to output models and artifacts')
    parser.add_argument('--test', action='store_true', help='Run unit tests and exit')
    
    args = parser.parse_args()
    
    if args.test:
        success = run_tests()
        sys.exit(0 if success else 1)
        
    # Ensure output dir exists
    if args.output_dir != '.' and not os.path.exists(args.output_dir):
        os.makedirs(args.output_dir)
        
    # If using default path, try to find it relative to script or root
    if args.data == DEFAULT_DATA_PATH:
         # Try logic assuming we are in lib/train
         potential_paths = [
             'health_data.csv',
             os.path.join(MODEL_DIR, 'health_data.csv'),
             os.path.join(os.path.dirname(os.path.dirname(MODEL_DIR)), 'health_data.csv') # Root
         ]
         for p in potential_paths:
             if os.path.exists(p):
                 args.data = p
                 break

    try:
        train(args.data, args.epochs, args.batch_size, args.output_dir)
    except Exception as e:
        logger.error(f"Training failed: {e}")
        sys.exit(1)

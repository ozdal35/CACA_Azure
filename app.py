import os
from dotenv import load_dotenv
from flask import Flask, render_template, jsonify
from flask_sqlalchemy import SQLAlchemy

# Load environment variables from a local .env file (if present)
load_dotenv()

app = Flask(__name__)

# Read DATABASE_URL from the environment; fall back to a local SQLite file
DEFAULT_DB_URL = 'sqlite:///sportwsb.db'
db_url = os.environ.get('DATABASE_URL', DEFAULT_DB_URL)

if db_url.startswith("postgres://"):
    db_url = db_url.replace("postgres://", "postgresql://", 1)

app.config['SQLALCHEMY_DATABASE_URI'] = db_url
app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False

db = SQLAlchemy(app)

# Application version (shown in the page footer and on /version) - used to see rolling updates
APP_VERSION = os.environ.get('APP_VERSION', '1.0')

@app.context_processor
def inject_app_version():
    return {"app_version": APP_VERSION}

# --- Database Models ---
class Product(db.Model):
    __tablename__ = 'product'
    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(80), nullable=False)
    category = db.Column(db.String(50), nullable=False)
    description = db.Column(db.String(200), nullable=False)
    price = db.Column(db.Float, nullable=False)

    def to_dict(self):
        return {"id": self.id, "name": self.name, "category": self.category,
                "description": self.description, "price": self.price}

# --- Initial Data Seed (tables are created automatically on startup) ---
with app.app_context():
    db.create_all()
    if not Product.query.first():
        db.session.add_all([
            Product(name="Football", category="Team sports", description="Size 5 match ball, hand-stitched", price=129.0),
            Product(name="Basketball", category="Team sports", description="Indoor/outdoor composite leather ball, size 7", price=149.0),
            Product(name="Running Shoes", category="Running", description="Lightweight cushioned shoes for road running", price=399.0),
            Product(name="Tennis Racket", category="Racket sports", description="Graphite racket, 300 g, strung", price=459.0),
            Product(name="Yoga Mat", category="Fitness", description="6 mm non-slip mat with carry strap", price=89.0),
            Product(name="Dumbbells 2x5 kg", category="Fitness", description="Pair of neoprene-coated dumbbells", price=119.0),
            Product(name="Cycling Helmet", category="Cycling", description="Ventilated road helmet with adjustable fit", price=249.0),
            Product(name="Swimming Goggles", category="Swimming", description="Anti-fog goggles with UV protection", price=59.0),
        ])
        db.session.commit()

# --- Routes ---
@app.route('/')
def index():
    products = Product.query.order_by(Product.category, Product.name).all()
    categories = sorted({p.category for p in products})
    return render_template('index.html', products=products, categories=categories)

@app.route('/products', methods=['GET'])
def products():
    return jsonify([p.to_dict() for p in Product.query.order_by(Product.id).all()]), 200

@app.route('/order', methods=['POST'])
def checkout():
    return jsonify({"status": "success", "message": "Order placed successfully!"}), 200

@app.route('/health', methods=['GET'])
def health_check():
    try:
        db.session.execute(db.select(1))
        return jsonify({"status": "ok", "database": "connected"}), 200
    except Exception as e:
        return jsonify({"status": "error", "database": str(e)}), 500

@app.route('/version', methods=['GET'])
def version():
    return jsonify({"app_version": APP_VERSION}), 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)

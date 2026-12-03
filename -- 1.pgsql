-- 1. Create the 'product' table (the app also creates it automatically on startup)
CREATE TABLE IF NOT EXISTS product (
    id SERIAL PRIMARY KEY,
    name VARCHAR(80) NOT NULL,
    category VARCHAR(50) NOT NULL,
    description VARCHAR(200) NOT NULL,
    price FLOAT NOT NULL
);

-- 2. Add one product
INSERT INTO product (name, category, description, price)
VALUES ('Football', 'Team sports', 'Size 5 match ball, hand-stitched', 129.0);

-- 3. Check the table contents
SELECT * FROM product;

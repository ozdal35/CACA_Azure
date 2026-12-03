import os
from sqlalchemy import create_engine, text

# Connection string do bazy w Azure PostgreSQL
DATABASE_URL = os.environ["DATABASE_URL"]  # set it in your shell / .env (never hardcode passwords)

def test_azure_db():
    print("Próba połączenia z bazą danych w Azure...")
    try:
        engine = create_engine(DATABASE_URL)
        with engine.connect() as connection:
            print("Połączono pomyślnie! Wykonuję zapytanie SELECT...")
            
            # Read rows from the product table
            result = connection.execute(text("SELECT id, name, price FROM product;"))
            
            print("\n--- WYNIKI Z BAZY AZURE ---")
            for row in result:
                print(f"ID: {row[0]} | Nazwa: {row[1]} | Cena: {row[2]} PLN")
                
    except Exception as e:
        print(f"\nBłąd podczas łączenia lub wykonywania zapytania: {e}")

if __name__ == "__main__":
    test_azure_db()
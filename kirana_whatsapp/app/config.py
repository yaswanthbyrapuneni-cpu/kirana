from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    whatsapp_access_token: str
    whatsapp_verify_token: str
    central_number_id: str

    gemini_api_key: str

    supabase_url: str
    supabase_service_key: str

    environment: str = "development"
    owner_reply_timeout_minutes: int = 120
    initial_search_radius_km: float = 2.0
    search_radius_increment_km: float = 3.0
    max_search_radius_km: float = 10.0

    class Config:
        env_file = ".env"


settings = Settings()

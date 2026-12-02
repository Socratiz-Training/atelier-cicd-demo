# Image de l'application, construite par GitHub Actions après chaque fusion sur main.
FROM python:3.12-slim

# Renseignés par le pipeline : la page affiche ainsi le commit réellement déployé.
ARG VERSION_DEPLOYEE=inconnue
ARG DATE_CONSTRUCTION=
ENV VERSION_DEPLOYEE=${VERSION_DEPLOYEE} \
    DATE_CONSTRUCTION=${DATE_CONSTRUCTION} \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8000

WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app ./app
COPY migrations ./migrations

# L'application ne tourne pas en root.
RUN useradd --create-home appli
USER appli

EXPOSE 8000
# PORT est lu au démarrage : les plateformes d'hébergement l'imposent souvent.
CMD ["sh", "-c", "uvicorn app.main:app --host 0.0.0.0 --port ${PORT}"]

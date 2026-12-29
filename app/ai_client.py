"""
ai_client.py - everything that talks to Amazon Bedrock (the AI service) lives here.

Simple words: Bedrock is an "AI vending machine" run by AWS. We send a question,
it sends back an answer, and AWS bills per token (roughly per word piece).

Two "assistants" share the same ask() method, so app.py does not care which one runs:
  MockAssistant    -> fake answers, no AWS needed (laptop + unit tests + CI)
  BedrockAssistant -> real answers from a Bedrock model via the Converse API
AI_MODE=mock|bedrock (environment variable) picks one. Default = mock (safe + free).

Where do AWS permissions come from? boto3 finds credentials automatically:
  - on your laptop: your ~/.aws credentials (mounted into the container)
  - in EKS: EKS Pod Identity hands the pod temporary credentials. No keys in code.
"""

import logging
import os

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

logger = logging.getLogger(__name__)

# The "system prompt" = hidden instructions the model follows for every question.
# It keeps answers on-topic and short (short answers = faster + cheaper).
SYSTEM_PROMPT = (
    "You are a friendly AI DevOps assistant for beginners. Answer questions about "
    "cloud computing, AWS, Docker, Kubernetes, CI/CD, Terraform, Linux and networking. "
    "Explain in simple words, use a real-life analogy when helpful, and keep answers "
    "under 150 words. If the question is not about these topics, politely say you only "
    "help with Cloud and DevOps questions."
)

DEFAULT_MODEL_ID = "apac.amazon.nova-lite-v1:0"


class AIServiceError(Exception):
    """Raised when the AI cannot answer (no permission, timeout, throttling, bad model...).
    app.py turns this into a friendly HTTP 503 instead of crashing."""


class MockAssistant:
    """Fake AI: returns a fixed answer instantly. Free, offline, predictable."""

    mode = "mock"
    model_id = "mock"

    def ask(self, question: str) -> dict:
        answer = (
            f'(mock mode) You asked: "{question}". In bedrock mode, a real AI model '
            "would answer here. Set AI_MODE=bedrock to use Amazon Bedrock."
        )
        return {"answer": answer, "usage": {"inputTokens": 0, "outputTokens": 0}}


class BedrockAssistant:
    """Real AI: calls Amazon Bedrock's Converse API.

    The Converse API is ONE standard request format for every Bedrock model, so
    switching models (Nova -> Claude) only means changing BEDROCK_MODEL_ID.

    client: you can pass a fake client in unit tests ("dependency injection"),
    so tests never call AWS. In real use it stays None and is created on first use.
    """

    mode = "bedrock"

    def __init__(self, model_id: str, region: str, max_tokens: int = 400, client=None):
        self.model_id = model_id
        self.region = region
        self.max_tokens = max_tokens
        self._client = client

    def _get_client(self):
        if self._client is None:
            # Timeouts + limited retries: never let a slow AI call hang a web worker.
            # 2 attempts x 20s read timeout stays below gunicorn's 60s worker timeout.
            config = Config(
                connect_timeout=3,
                read_timeout=20,
                retries={"max_attempts": 2, "mode": "standard"},
            )
            self._client = boto3.client("bedrock-runtime", region_name=self.region, config=config)
        return self._client

    def ask(self, question: str) -> dict:
        try:
            response = self._get_client().converse(
                modelId=self.model_id,
                system=[{"text": SYSTEM_PROMPT}],
                messages=[{"role": "user", "content": [{"text": question}]}],
                # maxTokens caps the answer length = caps the cost of every request.
                # Low temperature = more focused, less "creative" answers.
                inferenceConfig={"maxTokens": self.max_tokens, "temperature": 0.3},
            )
        except (BotoCoreError, ClientError) as exc:
            # BotoCoreError = network/timeout/no credentials; ClientError = AWS said no
            logger.error("Bedrock call failed: %s", exc)
            raise AIServiceError(str(exc)) from exc

        blocks = response.get("output", {}).get("message", {}).get("content", [])
        answer = "".join(block.get("text", "") for block in blocks).strip()
        if not answer:
            raise AIServiceError("Bedrock returned an empty answer")

        usage = response.get("usage", {})
        input_tokens = usage.get("inputTokens", 0)
        output_tokens = usage.get("outputTokens", 0)
        # Log token counts (NOT the question text - user input can be private).
        logger.info(
            "Bedrock answered: model=%s input_tokens=%s output_tokens=%s",
            self.model_id,
            input_tokens,
            output_tokens,
        )
        return {
            "answer": answer,
            "usage": {"inputTokens": input_tokens, "outputTokens": output_tokens},
        }


def build_assistant_from_env():
    """Reads AI_MODE and friends from environment variables (set by Helm in EKS)."""
    mode = os.getenv("AI_MODE", "mock").strip().lower()
    if mode == "bedrock":
        return BedrockAssistant(
            model_id=os.getenv("BEDROCK_MODEL_ID", DEFAULT_MODEL_ID),
            region=os.getenv("AWS_REGION", "ap-south-1"),
            max_tokens=int(os.getenv("AI_MAX_TOKENS", "400")),
        )
    return MockAssistant()

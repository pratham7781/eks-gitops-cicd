"""
test_ai_client.py - unit tests for ai_client.py, with a FAKE Bedrock client.

BedrockAssistant accepts a "client" argument, so we hand it FakeBedrockClient
instead of the real boto3 client. This is DEPENDENCY INJECTION: the code does not
create its own dependency, so tests can plug in a fake. No AWS calls, no cost,
and the tests give the same result every time.
"""

import pytest
from botocore.exceptions import ClientError

from ai_client import (
    SYSTEM_PROMPT,
    AIServiceError,
    BedrockAssistant,
    MockAssistant,
    build_assistant_from_env,
)

GOOD_RESPONSE = {
    "output": {"message": {"role": "assistant", "content": [{"text": "A pod is ..."}]}},
    "usage": {"inputTokens": 42, "outputTokens": 17, "totalTokens": 59},
    "stopReason": "end_turn",
}


class FakeBedrockClient:
    """Pretends to be boto3's bedrock-runtime client. Records every call it gets."""

    def __init__(self, response=None, error=None):
        self.response = response
        self.error = error
        self.calls = []

    def converse(self, **kwargs):
        self.calls.append(kwargs)
        if self.error:
            raise self.error
        return self.response


def make_assistant(fake):
    return BedrockAssistant("apac.amazon.nova-lite-v1:0", "ap-south-1", max_tokens=123,
                            client=fake)


def test_parses_answer_and_token_usage():
    result = make_assistant(FakeBedrockClient(response=GOOD_RESPONSE)).ask("What is a pod?")
    assert result["answer"] == "A pod is ..."
    assert result["usage"] == {"inputTokens": 42, "outputTokens": 17}


def test_sends_model_system_prompt_and_token_limit():
    fake = FakeBedrockClient(response=GOOD_RESPONSE)
    make_assistant(fake).ask("What is a pod?")
    call = fake.calls[0]
    assert call["modelId"] == "apac.amazon.nova-lite-v1:0"
    assert call["system"] == [{"text": SYSTEM_PROMPT}]
    assert call["inferenceConfig"]["maxTokens"] == 123
    assert call["messages"][0]["content"][0]["text"] == "What is a pod?"


def test_aws_errors_become_ai_service_error():
    error = ClientError({"Error": {"Code": "AccessDeniedException", "Message": "no"}}, "Converse")
    with pytest.raises(AIServiceError):
        make_assistant(FakeBedrockClient(error=error)).ask("hi")


def test_empty_answer_is_an_error():
    empty = {"output": {"message": {"content": []}}, "usage": {}}
    with pytest.raises(AIServiceError):
        make_assistant(FakeBedrockClient(response=empty)).ask("hi")


def test_defaults_to_mock_mode(monkeypatch):
    monkeypatch.delenv("AI_MODE", raising=False)
    assert isinstance(build_assistant_from_env(), MockAssistant)


def test_bedrock_mode_reads_settings_from_env(monkeypatch):
    monkeypatch.setenv("AI_MODE", "bedrock")
    monkeypatch.setenv("BEDROCK_MODEL_ID", "apac.amazon.nova-lite-v1:0")
    monkeypatch.setenv("AWS_REGION", "ap-south-1")
    assistant = build_assistant_from_env()
    assert isinstance(assistant, BedrockAssistant)
    assert assistant.model_id == "apac.amazon.nova-lite-v1:0"
    assert assistant.region == "ap-south-1"

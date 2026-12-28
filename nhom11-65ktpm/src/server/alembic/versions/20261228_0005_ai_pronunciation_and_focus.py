"""ai message pronunciation and conversation focus

Revision ID: 0005
Revises: 0004
Create Date: 2026-12-28 10:00:00.000000

"""
from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

# revision identifiers, used by Alembic.
revision: str = '0005'
down_revision: str | None = '0004'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

_JSON = sa.JSON().with_variant(postgresql.JSONB(astext_type=sa.Text()), 'postgresql')


def upgrade() -> None:
    op.add_column('ai_conversations', sa.Column('focus', _JSON, nullable=True))
    op.add_column('ai_messages', sa.Column('pronunciation', _JSON, nullable=True))


def downgrade() -> None:
    op.drop_column('ai_messages', 'pronunciation')
    op.drop_column('ai_conversations', 'focus')

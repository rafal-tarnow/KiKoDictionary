"""Add spaced repetition (SM-2) state to sentences

Istniejące zdania zostają nietknięte i zaczynają jako "nowe" (due_at = NULL).

Revision ID: c4e8b1a6d2f7
Revises: a7c3e9f2b1d4
Create Date: 2026-12-27 12:30:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'c4e8b1a6d2f7'
down_revision: Union[str, Sequence[str], None] = 'a7c3e9f2b1d4'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    with op.batch_alter_table('sentences', schema=None) as batch_op:
        batch_op.add_column(sa.Column('due_at', sa.DateTime(timezone=True), nullable=True))
        batch_op.add_column(sa.Column('interval_days', sa.Float(), server_default='0', nullable=False))
        batch_op.add_column(sa.Column('ease_factor', sa.Float(), server_default='2.5', nullable=False))
        batch_op.add_column(sa.Column('repetitions', sa.Integer(), server_default='0', nullable=False))
        batch_op.add_column(sa.Column('lapses', sa.Integer(), server_default='0', nullable=False))
        batch_op.add_column(sa.Column('last_reviewed_at', sa.DateTime(timezone=True), nullable=True))
        batch_op.create_index('ix_sentences_user_due', ['user_id', 'due_at'], unique=False)


def downgrade() -> None:
    """Downgrade schema."""
    with op.batch_alter_table('sentences', schema=None) as batch_op:
        batch_op.drop_index('ix_sentences_user_due')
        batch_op.drop_column('last_reviewed_at')
        batch_op.drop_column('lapses')
        batch_op.drop_column('repetitions')
        batch_op.drop_column('ease_factor')
        batch_op.drop_column('interval_days')
        batch_op.drop_column('due_at')

"""Add player_items (lista Playera)

Nowa tabela; istniejące zdania zostają nietknięte.

Revision ID: e5f9c2b7a3d8
Revises: c4e8b1a6d2f7
Create Date: 2026-12-30 15:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'e5f9c2b7a3d8'
down_revision: Union[str, Sequence[str], None] = 'c4e8b1a6d2f7'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table(
        'player_items',
        sa.Column('id', sa.Integer(), nullable=False),
        sa.Column('user_id', sa.String(), nullable=False),
        sa.Column('sentence_id', sa.Integer(), nullable=False),
        sa.Column('position', sa.Integer(), nullable=False),
        sa.ForeignKeyConstraint(['sentence_id'], ['sentences.id'], ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('sentence_id'),
    )
    op.create_index('ix_player_items_user_position', 'player_items', ['user_id', 'position'], unique=False)


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_index('ix_player_items_user_position', table_name='player_items')
    op.drop_table('player_items')

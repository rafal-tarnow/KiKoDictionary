"""Add pause_auto to player_settings (cisza dobierana do długości zdania)

Zapisane ustawienia zostają bez zmian (pause_auto = false).

Revision ID: c3e8f5a2d7b4
Revises: a9d4c7e1b5f2
Create Date: 2026-12-31 12:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'c3e8f5a2d7b4'
down_revision: Union[str, Sequence[str], None] = 'a9d4c7e1b5f2'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.add_column('player_settings', sa.Column('pause_auto', sa.Boolean(), server_default=sa.false(), nullable=False))


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_column('player_settings', 'pause_auto')

.PHONY: deps_table_update modified_only_fixup extra_style_checks quality style fixup fix-copies test test-examples sample-train, setup-project

# make sure to test the local checkout in scripts and not the pre-installed one (don't use quotes!)
export PYTHONPATH = src

check_dirs := examples scripts src tests utils benchmarks

modified_only_fixup:
	$(eval modified_py_files := $(shell python utils/get_modified_files.py $(check_dirs)))
	@if test -n "$(modified_py_files)"; then \
		echo "Checking/fixing $(modified_py_files)"; \
		ruff check $(modified_py_files) --fix; \
		ruff format $(modified_py_files);\
	else \
		echo "No library .py files were modified"; \
	fi

# Update src/diffusers/dependency_versions_table.py

deps_table_update:
	@python setup.py deps_table_update

deps_table_check_updated:
	@md5sum src/diffusers/dependency_versions_table.py > md5sum.saved
	@python setup.py deps_table_update
	@md5sum -c --quiet md5sum.saved || (printf "\nError: the version dependency table is outdated.\nPlease run 'make fixup' or 'make style' and commit the changes.\n\n" && exit 1)
	@rm md5sum.saved

# autogenerating code

autogenerate_code: deps_table_update

# Check that the repo is in a good state

repo-consistency:
	python utils/check_dummies.py
	python utils/check_repo.py
	python utils/check_inits.py

# this target runs checks on all files

quality:
	ruff check $(check_dirs) setup.py
	ruff format --check $(check_dirs) setup.py
	doc-builder style src/diffusers docs/source --max_len 119 --check_only
	python utils/check_doc_toc.py

# Format source code automatically and check is there are any problems left that need manual fixing

extra_style_checks:
	python utils/custom_init_isort.py
	python utils/check_doc_toc.py --fix_and_overwrite

# this target runs checks on all files and potentially modifies some of them

style:
	ruff check $(check_dirs) setup.py --fix
	ruff format $(check_dirs) setup.py
	doc-builder style src/diffusers docs/source --max_len 119
	${MAKE} autogenerate_code
	${MAKE} extra_style_checks

# Super fast fix and check target that only works on relevant modified files since the branch was made

fixup: modified_only_fixup extra_style_checks autogenerate_code repo-consistency

# Make marked copies of snippets of codes conform to the original

fix-copies:
	python utils/check_copies.py --fix_and_overwrite
	python utils/check_dummies.py --fix_and_overwrite

# Run tests for the library

test:
	python -m pytest -n auto --dist=loadfile -s -v ./tests/

# Run tests for examples

test-examples:
	python -m pytest -n auto --dist=loadfile -s -v ./examples/


# Release stuff

pre-release:
	python utils/release.py

pre-patch:
	python utils/release.py --patch

post-release:
	python utils/release.py --post_release

post-patch:
	python utils/release.py --post_release --patch

sample-train:
	accelerate launch --mixed_precision="fp16"  examples/text_to_image/train_text_to_image.py \
	--train_data_dir data/kanji_images_256/captions.csv \
	--pretrained_model_name_or_path="CompVis/stable-diffusion-v1-4" \
	--use_ema \
	--resolution=256 --center_crop \
	--train_batch_size=64 \
	--gradient_accumulation_steps=4 \
	--gradient_checkpointing \
	--validation_epochs=8 \
	--num_train_epochs=7 \
	--learning_rate=1e-05 \
	--max_grad_norm=1 \
	--lr_scheduler="constant" --lr_warmup_steps=30 \
	--output_dir="kanji-model-256wup" 
	accelerate launch --mixed_precision="fp16"  examples/text_to_image/train_text_to_image.py \
	--train_data_dir data/kanji_images_128/captions.csv \
	--pretrained_model_name_or_path=kanji-model-256wup \
	--use_ema \
	--resolution=128 --center_crop \
	--train_batch_size=64 \
	--gradient_accumulation_steps=4 \
	--gradient_checkpointing \
	--validation_epochs=3 \
	--num_train_epochs=8 \
	--learning_rate=1e-05 \
	--max_grad_norm=1 \
	--lr_scheduler="constant_with_warmup" --lr_warmup_steps=30 \
	--output_dir="kanji-model-256-128wup" \
	--report_to="wandb" \
	# accelerate launch --mixed_precision="fp16"  examples/text_to_image/train_text_to_image.py \
	# --train_data_dir data/kanji_images_128/captions.csv \
	# --pretrained_model_name_or_path="CompVis/stable-diffusion-v1-4" \
	# --use_ema \
	# --resolution=128 --center_crop \
	# --train_batch_size=64 \
	# --gradient_accumulation_steps=4 \
	# --gradient_checkpointing \
	# --validation_epochs=3 \
	# --num_train_epochs=15 \
	# --learning_rate=1e-05 \
	# --max_grad_norm=1 \
	# --lr_scheduler="constant_with_warmup" --lr_warmup_steps=0 \
	# --output_dir="kanji-model" \
	# --report_to="wandb" \
	# # --max_train_steps=30 \

setup-project:
	pip install .
	cd examples/text_to_image && pip install -r requirements.txt
	wandb login